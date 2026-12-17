# Vision

### Cross framework, cross platform computer vision library for Haxe.
  
 - [**Structure**](https://github.com/ShaharMS/Vision/blob/main/README.md#structure)
 - [**Tutorials**](https://github.com/ShaharMS/Vision/blob/main/README.md#tutorials)
 - [**Versioning**](https://github.com/ShaharMS/Vision/blob/main/README.md#versioning)
 - [**About**](https://github.com/ShaharMS/Vision/blob/main/README.md#about)
 - [**Roadmap**](https://github.com/ShaharMS/Vision/blob/main/ROADMAP.md)
 - [**Changelog**](https://github.com/ShaharMS/Vision/blob/main/CHANGELOG.md)
 - [**Define List**](https://github.com/ShaharMS/Vision/blob/main/README.md#define-list)


# Structure

This Library is organized into 5 subfolders, and one important file:

 - [**`ds`**](https://github.com/ShaharMS/Vision/tree/main/src/vision/ds) - contains Vision's data structures & types. Some functions and
Features require different return types which aren't basic - such as lines, rays or points.
Those can be found inside this folder.
 - [**`tools`**](https://github.com/ShaharMS/Vision/tree/main/src/vision/tools) - contains classes that extend the functionality of certain aspects of the library.
For example, `MathTools` is a superset of the `Math` class from the standard library, and also adds many features related to finding data related to lines, rays and points.
 - [**`algorithms`**](https://github.com/ShaharMS/Vision/tree/main/src/vision/algorithms) - contains every complex algorithm this library uses. They're all contained in one folder to help you learn from them :). **If you feel like some algorithms 
are lacking/have unclear documentation, please open an issue about it**
 - [**`exceptions`**](https://github.com/ShaharMS/Vision/tree/main/src/vision/exceptions) - contains the errors usually thrown by Vision. **Notice - those errors are present just to let you know if you did something unexpected. If you want to get 
rid of them, define `vision_quiet`.**
 - [**`helpers`**](https://github.com/ShaharMS/Vision/tree/main/src/vision/helpers) - contains some helper classes that may be used by Vision. Theres nothing preventing you from using them yourself though...
 - [**`Vision.hx`**](https://github.com/ShaharMS/Vision/tree/main/src/vision/Vision.hx) - contains all image manipulation/computer vision methods. After 1.0.0, this class should always remain backwards compatible. It is always recommended to use the methods from this class instead for using the ones in the wanted algorithm's class, since the ones in `Vision` are much less likely to break compatibility, are usually simpler to use, and have much better documentation.



# Tutorials

Vision builds without the `format` haxelib. To enable its PNG and BMP codecs,
install it with `haxelib install format` and add `--library format` to your build.

For more tutorials (or further details about the tutorials here) check out the links below:

 - [`Vision` Tutorials On The Haxe Learning Center](https://spacebubble-io.pages.dev/haxe/?name=Vision)

---
### Creating an image

Create a blank image for drawing:
```haxe
var image = new Image(200, 300, Color.WHITE); //creates a new, 200x300 image with a white background
```

Drawing:
```haxe
image.setPixel(10, 35, 0xff3204);
image.drawLine(1,1, 34, 67, Color.LIME);
```

Create an image from a URL:
```haxe
var image:Image;
ImageTools.loadFromFile("https://upload.wikimedia.org/wikipedia/commons/thumb/f/f0/Valve_original_%281%29.PNG/300px-Valve_original_%281%29.PNG",
    data -> {
        image = data;
    }
);
```

---
### Basic Image Manipulation

```haxe
import vision.ds.Kernels;

Vision.grayscale(image);
Vision.sharpen(image);
var blurred = Vision.convolve(image, Kernels.boxBlur());
```
OR
```haxe
import vision.ds.Kernels;
using vision.Vision;

image.grayscale();
image.sharpen();
var blurred = image.convolve(Kernels.boxBlur());
```
---

### CRT, grain and grading

`Vision.crt`, `Vision.grain` and `Vision.grade` return new images. Each preserves
alpha and only changes pixels inside the active view. The batch equivalents
can be chained and committed together.

```haxe
final screen = Vision.crt(frame, {direction: Both, spacing: 3, strength: 0.3});
final faded = photo.accelerate()
    .grade({curve: [{x: 0, y: 0.09}, {x: 1, y: 0.95}], saturation: 0.75})
    .grain({amount: 0.08, size: 2, seed: 17})
    .commit();
```

Choose `Horizontal`, `Vertical` or `Both` for the scanlines. Grain uses image
coordinates and a seed so repeated edits can reproduce the pattern. Grade
maps normalized input values to output values with a master curve followed by
optional red, green and blue curves. Finish with saturation and blend strength.

These commands run on WebGPU for rectangular selections when available.
On other backends or with a masked selection, the batch runs on the CPU.

### Image views and acceleration

Views are independent regions in image coordinates. Use `ImageView.rectangle`,
`ellipse`, `rhombus`, `polygon` with optional holes, or `path` with closed
polygonal contours. Curves must be flattened into points before constructing a path.
Combine regions with `union`, `intersect`, `subtract`, and bounded `invert`.
`translate` and `scale` retain a live reference to their source region.

```haxe
import vision.ds.ImageView;

final selection = ImageView.ellipse(20, 20, 180, 120)
    .subtract(ImageView.rectangle(80, 40, 20, 80));
image.setView(selection);
image.fillRect(0, 0, image.width, image.height, Color.RED);

final result = image.accelerate()
    .invert()
    .setView(ImageView.rectangle(30, 30, 40, 40))
    .threshold(128)
    .removeView()
    .commit();
```

Pixel reads address the whole image. Drawing and manipulation write inside the
active selection. Convolution writes selected pixels and samples surrounding
pixels, including pixels outside the selection. Null selects the whole image.
An explicitly empty region selects no pixels.

A batch snapshots the active view when opened and each view passed to `setView`.
View commands apply to subsequent operations within that batch. They preserve the
source image's active view. New-image commits return an image without a view.
Canvas resize resamples the entire canvas and scales the batch selection.
Canvas crop extracts the requested rectangle and translates the batch selection.

For mutable regions, use `ImageView.mask` and `setMaskPixel`, or replace polygon
contours with `setContours`. `fromAlpha` copies an image's alpha into a binary mask.
`predicate(bounds, test)` evaluates a bounded Haxe predicate into a cached mask.
Call `invalidate()` after changing state captured by the predicate. Shared views
reflect edits in every image that references them. Batch snapshots remain stable.

CPU traversal and GPU dispatch are restricted to the selection bounds. Native
Vulkan, Metal and Direct3D transforms and convolution support cached selection
masks. Browser transforms can use rectangular selections on WebGPU and masked
selections on WebGL. Preparing a complex selection can take CPU time even when
the pixel operation runs on the GPU.

Every call in a chain returns the same `ImageAcceleration` object on every
target. This alias resolves to the concrete backend so editor documentation
shows its GPU support and CPU fallback rules. One unsupported command can make the entire batch run on the CPU.
`Image.toJsCanvas()` and `Image.toJsImage()` return `JsCanvas` and `JsImage`.
The corresponding `Image.fromJsCanvas()` and `Image.fromJsImage()` methods
copy their pixels into a new image. Browsers use native DOM elements.
System targets use independent in-memory snapshots. Code that calls browser
DOM methods directly requires a browser.
Geometric primitives use constant storage, path storage scales with vertices,
and mutable masks use one bit per pixel. Compiled complex regions use one
32-bit membership word per pixel inside their clipped bounding rectangle.

Vision files save dimensions and pixels. New exports omit selection state.
Loading still supports legacy Vision files with 11-byte or 21-byte headers.

---

### Variable fonts

Load the font once, then select axes in the font’s own design units.

```haxe
final font = Font.fromBytes(fontBytes);
final headline = font.withAxes(["wght" => 650.0]);
final image = headline.toImage("Vision", {size: 36});
```

`getAxes()` lists the available tags and bounds. `getAxisValues()` returns the
current coordinates. Each selected instance owns its glyph cache. TrueType and
CFF2 glyph outlines and horizontal metrics use the selected axes. For fonts with
language-specific shaping, pass an OpenType tag in `TextOptions.openTypeLanguage`.

Portable text resolves bidirectional runs and uses the font’s OpenType
substitution and positioning tables. The pure Haxe shaper handles joining
scripts, Indic and Khmer syllables, and [Universal Shaping](https://learn.microsoft.com/en-us/typography/script-development/use)
scripts such as Tibetan, Javanese, Balinese, and Sinhala.

Browser Screen starts with WebGL or Canvas 2D and can switch to WebGPU when a
device becomes available. The Screen methods stay synchronous. WebGPU draws
keep bounded source snapshots for synchronous capture and recovery. Browser
fullscreen must be requested from a user gesture.

Use `screen.run(() -> screen.draw(image))` to deliver a frame callback on any
target. Native `poll()` blocks for the next frame. On the browser, `run()` schedules
the callback and returns control so the browser can present.

WebGPU batches can invert, average grayscale, or threshold rectangular image
regions. WebGL supports those operations on masked regions. The CPU handles
weighted grayscale and operations unsupported by the available graphics backend.

### Kernels, matrices, and transforms in Vision 3

Use `Matrix2D.fromRows` for custom coefficients, or a factory such as
`Kernels.boxBlur()` or `Kernels.gaussian(5, 1)`. `Vision.convolve` applies
the weights as supplied and returns a new image. Kernel dimensions must be
positive and odd. The center is the anchor, row and column orientation is
preserved, and samples outside the image repeat the nearest border pixel.
The source alpha is preserved. Blur presets have unit total weight.

Build coordinate maps with `Transform2D` and apply them to points or images.

```haxe
import vision.Vision;
import vision.ds.Matrix2D;
import vision.ds.Transform2D;

var transform = Transform2D.rotationDegrees(30).then(Transform2D.translation(10, 5));
var warped = Vision.affineTransform(image, transform);
var coefficients:Matrix2D = transform; // Independent mutable copy.
var custom = Transform2D.fromMatrix(coefficients); // Checks and copies the 3x3 matrix.
```

`Transform2D.apply(point)` handles affine and projective coordinates and
throws for points that map to infinity. Use `Vision.projectiveTransform`
when the homogeneous denominator varies with position. For linear algebra,
`Matrix2D.identity(size)` creates an identity matrix of the requested size.

### Implicit Conversions From/To Framework Specific Graphical Types

```haxe
import openfl.display.BitmapData;
import vision.ds.Image;

var future = BitmapData.loadFromFile("https://upload.wikimedia.org/wikipedia/commons/thumb/f/f0/Valve_original_%281%29.PNG/300px-Valve_original_%281%29.PNG");
future.onComplete(bitmapData -> {
	var image:Image = bitmapData; // converts the given openfl.display.BitmapData to vision.ds.Image
   // The conversions are lossless, so you never lose data.
	addChild(new Bitmap(image)); //converts back to a BitmapData.
});
```
---

### Using `MathTools`

```haxe
import vision.tools.MathTools;
using vision.tools.MathTools;

var ray = new Ray2D({x: 0, y: 0}, 1); //f(x) = x
trace(ray.distanceFromRayToPoint2D({1, 0}) /* function from MathTools */); // sqrt(2) / 2
trace(MathTools.median([[12, 123, 321, 4, 333], [12, 123, 145, 321, 4], [12, 123, 264, 321, 4], [12, 123, 234, 321, 4]].flatten())); //123;
//you can even chain calls
trace([[[[[1, 2, 3, 4], [5, 6, 7]]]]].flatten().flatten().flatten().flatten().median()); // 4
```

# Versioning

Vision's versioning will try to follow semver's specifications as accuratly as possible. Here is a list of what can change across version types:

> ✔️: This type of modification is allowed  
> ❌: This type of modification is disallowed  
> ❓: This type of modification may occur from time to time  

<table>
    <tr>
        <th>Version Type</th>
        <th>Changes Allowed</th>
    </tr>
    <tr>
        <td>patch (x.x.Y)</td>
        <td><table>
            <tr>
                <td>code changes</td>
                <td>✔️</td>
            </tr>
            <tr>
                <td>documentation</td>
                <td>✔️</td>
            </tr>
            <tr>
                <td>deprecation notices</td>
                <td>❌</td>
            </tr>
            <tr>
                <td>Implementation overhauls</td>
                <td>❌</td>
            </tr>
            <tr>
                <td>API additions</td>
                <td>❓</td>
            </tr>
            <tr>
                <td>API changes</td>
                <td>❌</td>
            </tr>
            <tr>
                <td>Major API changes</td>
                <td>❌</td>
            </tr>
        </table></td>
    </tr>
    <tr>
        <td>minor (x.Y.x)</td>
        <td><table>
            <tr>
                <td>code changes</td>
                <td>✔️</td>
            </tr>
            <tr>
                <td>documentation</td>
                <td>✔️</td>
            </tr>
            <tr>
                <td>deprecation notices</td>
                <td>✔️</td>
            </tr>
            <tr>
                <td>Implementation overhauls</td>
                <td>✔️</td>
            </tr>
            <tr>
                <td>API additions</td>
                <td>✔️</td>
            </tr>
            <tr>
                <td>API changes</td>
                <td>❓</td>
            </tr>
            <tr>
                <td>Major API changes</td>
                <td>❌</td>
            </tr>
        </table></td>
    </tr>
    <tr>
        <td>major (Y.x.x)</td>
        <td><table>
            <tr>
                <td>code changes</td>
                <td>✔️</td>
            </tr>
            <tr>
                <td>documentation</td>
                <td>✔️</td>
            </tr>
            <tr>
                <td>deprecation notices</td>
                <td>✔️</td>
            </tr>
            <tr>
                <td>Implementation overhauls</td>
                <td>✔️</td>
            </tr>
            <tr>
                <td>API additions</td>
                <td>✔️</td>
            </tr>
            <tr>
                <td>API changes</td>
                <td>✔️</td>
            </tr>
            <tr>
                <td>Major API changes</td>
                <td>✔️</td>
            </tr>
        </table></td>
    </tr>
</table>


# About 

**Vision** is a cross framework, cross platform Computer Vision & Image Manipulation library for [Haxe](https://haxe.org/).  
This library exists to provide CV & IM capabilities to Haxe projects, naturally:

### What Does That Mean?

Basically, if you're using HaxeFlixel for example, you should be able to easily use an FlxSprite as
an image to process, or if you're using OpenFL you should be able to use bitmaps and sprites to process.

### Why Does This Library Exist?

One of the problems i have with Haxe is the lack of non-game utilities and libraries. my goal is to provide those utilities, and make app development in Haxe easier.

### Contributions Are Welcomed.

I'm not the best at everything I do, especially in fields like computer vision, with which im not the most familiar. That means there are bound to be mistakes/bugs. Because of that, every issue, pull request or code review is welcomed. **Help me make this library bigger and better for everyone :)**

### About Documentation

Install Dox with `haxelib install dox 1.6.0` and run `haxe docs.hxml` from the
repository root. Open `bin/docs/index.html` to browse the shared API generated
from the Haxe interpreter and browser builds.

One of the things I can't stand with libraries similar to this one is the lack of docs, and unclear, obfuscated code.

If you see some code that you think is not understandable, or some place that lacks documentation, or even inaccurate/unclear documentation, please open an issue about it, and I'd try to resolve it asap ;).






## Define List:

| Define | Meaning | Versions |
| :---: | --- | :---: |
| `vision_disable_point_alloc_optimization` | enabling this makes every `IntPoint2D` allocate two integers as a class instance instead of working as an abstract over a 64 bit integer. The allocation optimization is enabled by default to reduce allocations, but you can flip this flag if your'e capped to 32bit integers | 1.0.0 - now |
| `vision_better_grayscale` | Uses weighted grayscale instead of an equal RGB average in the legacy Sobel, Prewitt, Roberts Cross and Laplacian filters. The public grayscale method also offers a direct option for its weighting. | 1.0.0 - now |
| `vision_quiet` | Enables tolerant behavior where implemented. For example, even Gaussian kernel sizes are adjusted and an out-of-bounds `getPixel` call on a nonempty image reads the nearest pixel. Other validation errors can still be raised. | 1.0.0 - now |
| `vision_allow_resize` | When enabled, you can resize an image by directly setting its width/height property. Bilinear interpolation is used by default. If you wish to change this, change `defaultResizeAlgorithm` in `ImageTools`.| 1.0.0 - now |
| `vision_multithread` | Attempts to use multithreaded versions of some algorithms - might boost performance. Available on both web & sys. | 1.0.0 - now |
| `vision_higher_width_cap` | Previously enabled 32-bit image widths and view coordinates. Vision 3 uses them by default and can read legacy 16-bit headers. | 1.2.0 until 3.0.0 |
| `vision_fancy_array_access` | Enables a fancy, shortened way to access arrays of multi-dimensional arrays (specifically Array2D) using double square brackets: `array[[x, y]]`. Pass this define to enable the optional bracket rewrite. Without it, use direct `get` and `set` calls. | 2.0.0 - now |
| `vision_hlc_color_compile` | When compiling to C code using the C transpiler of Hashlink, the word TRANSPARENT can clash with existing `#define`s in the resulting C code. To work around this, the defines disables `Color.TRANSPARENT`. You can use `Color.TRANSPARENT_COLOR` instead. | 2.0.0 - now |
| `vision_disable_inline_protection` | Disables the inline-stripping build macro used on java, jvm, and lua targets. Leave this off unless you explicitly want inline fields preserved on those targets. Pay attention - inlining was disabled on these targets because of errors related to variable count/function size | 2.2.0 - now |
| `vision_hashlink_screen` | Enables Direct3D 11 Screen and Image acceleration on Windows HashLink builds using `vision_screen.hdll`. | 3.0.0 - now |
| `vision_vulkan` | Internal define set by Vision when Linux hxcpp builds find Vulkan and an X11 or Wayland SDK through pkg-config. Enables Vulkan Screen and Image acceleration. | 3.0.0 - now |


## Building a release candidate

Run `haxe test.hxml` and the relevant targets in `tests/ci/local-ci.hxml` before packaging. Tests require `utest`; the library itself does not.

For Neko builds, use `-dce full` to discard unreachable image methods that can exceed the VM function-scope limit. Local and GitHub CI apply this flag to the Neko batches.

### cppia runtime requirement

The cppia interpreter needs the pinned hxcpp array-compatibility fixes in [the host build instructions](tests/ci/cppia/README.md). In a source checkout run `bash tests/ci/cppia/build-host.sh`; release ZIPs include the same helper and patch under `cppia/`. The helper selects the documented hxcpp version in the active haxelib repository, so use an isolated repository if another project needs a different version. JIT mode is not qualified. Other targets do not use this patch.
