# Framework drawing smoke tests

Run the commands from the Vision repository root. The OpenFL and Heaps examples are small executable tests.

- Install Lime, OpenFL and hxcpp. Run `haxelib run openfl build tests/ci/openfl-drawing.xml windows -64` and run `bin/framework/openfl/windows/bin/VisionOpenFlSmoke.exe`. It checks the bitmap's contents and storage reuse during a frame event.
- Install Heaps. Compile with `haxe -lib vision -lib heaps -cp tests/ci -main HeapsDrawing --js bin/framework/heaps.js`, then open `tests/ci/heaps-drawing.html`. A passing run sets the page’s `data-result` to `pass` after checking texture identity and pixel readback.
- Compile the Flash smoke with `haxe -lib vision -cp tests/ci -main TargetSmoke --swf bin/framework/target.swf -D swf-header=64:64:30:000000`. In a Flash-compatible runtime a green frame indicates the image and bitmap shape checks passed.
- Generate HashLink/C with `haxe -lib vision -cp tests/ci -main TargetSmoke --hl bin/framework/hlc/main.c -D no-compilation -D hl-ver=1.16.0`. Link `main.c` against the matching HashLink C library, SSL import library, and headers, with the generated directory on the include path. The executable prints `Image smoke passed` on success.
