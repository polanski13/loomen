# Loomen

[Loom](https://github.com/TelegramMessenger/Loom), Telegram's declarative UI engine, running in the browser.

Loom describes a screen in a `.loom` file and draws it natively on Apple platforms. Loomen compiles the same Swift engine to WebAssembly and draws the same files on a web page. The goal is that a screen looks and behaves in the browser the way it does on a Mac.

This is an unofficial project and is not affiliated with Telegram. It is early work: the engine builds and passes its tests, and there is no ready-made demo page here yet.

## How it works

| Part | Where | What it does |
| --- | --- | --- |
| Engine | `engine/Sources/LoomCore` | Runs screens: state, layout, lists, animations. The same code as on a Mac, with small changes for 32-bit WebAssembly. |
| Foundation | `engine/Sources/LoomFoundation` | The part of Apple's Foundation that the engine needs, written from scratch to keep the download small. |
| Renderer | `engine/Devkit/desktop/Sources/LoomDesktop` | Turns the element tree into drawing commands and handles scrolling, gestures and motion. |
| Page | `engine/Devkit/web` | Plain JavaScript modules without dependencies. Shapes, text and pictures go to Canvas 2D, glass goes to WebGL. |

Each frame is recorded as a list of commands and compared with the previous one. Only the areas that differ are drawn again.

Screens are compiled ahead of time, so the browser build does not carry the Loom compiler.

## Status

Done:

- layout, text, pictures, vector icons, Lottie, gradients, masks
- lists with thousands of rows, nested scrolling, rubber banding
- springs, transitions and keyframes
- glass, with shaders generated from Loom's own Metal source
- scrolling: finished rows are kept as pictures and moved instead of being drawn again; glass, moving pictures and anything else that animates is drawn on top of them

In progress:

- a demo page and a playground

Not there yet:

- Safari, Firefox and phones have not been tested, only Chrome on a Mac
- selecting text with the mouse
- screen reader support

## Build

You need a Mac with Apple silicon, Xcode and Node.js.

```bash
tools/setup.sh
tools/build.sh
node tools/shaders.mjs
```

`setup.sh` downloads Swift 6.4.4, its WebAssembly SDK and `wasm-opt`, and verifies them. Everything goes into `.toolchain` and `build` inside this folder. `build.sh` writes `build/LoomWeb.wasm`. `shaders.mjs` writes the WebGL version of the glass shaders.

`node tools/size.mjs build/LoomWeb.wasm 1.25` prints the size of the engine and fails if it is over 1.25 MB with Brotli.

## Tests

| Command | What it checks |
| --- | --- |
| `node --test engine/Devkit/web/tests` | the page: recording, redrawing, text, pictures |
| `tools/test-desktop.sh` | the renderer |
| `tools/test-native.sh` | the engine on a Mac |
| `tools/test-build.sh && node --stack-size=3900 tools/test-run.mjs` | the engine's tests inside WebAssembly |
| `tools/twin/run.sh` | dates, numbers and text functions give the same results as Apple's Foundation |

## Changes to Loom

The first commit is Loom exactly as published, at `dadd4589`. Everything after it is Loomen, so the history shows each change made to the engine.

## Known limits

- Whole numbers are exact up to 2^53, as in JavaScript. On a Mac they are exact up to 2^63.
- Positions and sizes use 32-bit floats.
- Tests that start processes or threads run only on a Mac.

## Licence

MIT, the same as Loom. See [LICENSE](LICENSE).
