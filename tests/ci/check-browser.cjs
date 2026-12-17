const { chromium } = require('playwright-core');
const { join } = require('node:path');
const { pathToFileURL } = require('node:url');

/**
 * Runs the browser drawing checks and reads the result marker set by the Haxe
 * test reporter. Unhandled page errors fail the run even if the marker passes.
 */
async function main() {
  const browser = await chromium.launch({
    channel: 'chromium',
    // Use the same SwiftShader Vulkan configuration Chromium uses for canvas pixel tests.
    args: [
      '--enable-features=Vulkan', '--use-gl=angle', '--use-angle=swiftshader',
      '--use-vulkan=swiftshader', '--use-webgpu-adapter=swiftshader',
      '--disable-vulkan-surface', '--enable-unsafe-webgpu', '--enable-unsafe-swiftshader',
    ],
  });
  try {
    const page = await browser.newPage();
    const errors = [];
    await page.addInitScript(() => { window.visionRequireWebGpu = true; });
    page.on('console', message => console.log(message.text()));
    page.on('pageerror', error => {
      errors.push(error);
      console.error(error);
    });
    await page.goto(pathToFileURL(join(__dirname, 'drawing.html')).href);
    await page.locator('#vision-fullscreen-test').click({ timeout: 15000 });
    const resultMarker = page.locator('body[data-result]');
    await resultMarker.waitFor({ state: 'attached', timeout: 30000 });
    if (await resultMarker.getAttribute('data-result') !== 'pass' || errors.length > 0) {
      throw new Error('Vision browser tests failed');
    }
  } finally {
    await browser.close();
  }
}

main().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
