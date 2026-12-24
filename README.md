# Loomen

[Loom](https://github.com/TelegramMessenger/Loom), Telegram's declarative UI engine, running in the browser.

Loom describes a screen in a `.loom` file and draws it natively on Apple platforms. Loomen compiles the same Swift engine to WebAssembly and draws the same files on a web page. The goal is that a screen looks and behaves in the browser the way it does on a Mac.

This is an unofficial project and is not affiliated with Telegram. It is early work: the engine builds and passes its tests, and there is a **[live demo](https://polanski13.github.io/loomen/)**.

[![The demo page: a list of scenes, the Inbox scene running, and its source](demo/preview.jpg)](https://polanski13.github.io/loomen/)

## How it works

| Part | Where | What it does |
| --- | --- | --- |
| Engine | `engine/Sources/LoomCore` | Runs screens: state, layout, lists, animations. The same code as on a Mac, with small changes for 32-bit WebAssembly. |
| Foundation | `engine/Sources/LoomFoundation` | The part of Apple's Foundation that the engine needs, written from scratch to keep the download small. |
| Renderer | `engine/Devkit/desktop/Sources/LoomDesktop` | Turns the element tree into drawing commands and handles scrolling, gestures and motion. |
| Page | `engine/Devkit/web` | Plain JavaScript modules without dependencies. Shapes, text and pictures go to Canvas 2D, glass goes to WebGL. |

Each frame is recorded as a list of commands and compared with the previous one. Only the areas that differ are drawn again.

Screens are compiled ahead of time, so the engine does not carry the Loom compiler. The compiler is a second file, 1.14 MB with Brotli, and the demo loads it only when you press Edit.

## Status

Done:

- layout, text, pictures, vector icons, Lottie, gradients, masks
- lists with thousands of rows, nested scrolling, rubber banding
- springs, transitions, keyframes and elements that fly from one place to another (`matchedGeometry`)
- glass, with shaders generated from Loom's own Metal source
- scrolling: finished rows are kept as pictures and moved instead of being drawn again; glass, moving pictures and anything else that animates is drawn on top of them
- touch: taps, drags, flicks that roll on, the pull at the edge, long holds, the phone keyboard
- the keyboard: Tab walks the screen in Loom's order with the same focus ring as on the Mac, Enter and Space press, arrows move sliders and tabs, and Tab leaves the canvas at its end
- screen readers: the page keeps a tree of the names, roles, values and states that Loom describes, and pressing in it presses in Loom
- editing a screen in the browser: the picture follows every key and keeps its scroll position and values

Not there yet:

- Firefox and Android have not been tested. Chrome and Safari's engine are checked on a Mac, Safari on an iPhone only in the simulator
- pinching with two fingers, autocorrection and word suggestions on a phone
- selecting text with a finger, or across several texts at once
- the screen reader tree is compared with the one Chrome builds from it, but nobody has listened to it with VoiceOver or NVDA yet

## Build

You need a Mac with Apple silicon, Xcode and Node.js.

```bash
tools/setup.sh
tools/build.sh
tools/compiler.sh
node tools/shaders.mjs
```

`setup.sh` downloads Swift 6.4.4, its WebAssembly SDK and `wasm-opt`, and verifies them. Everything goes into `.toolchain` and `build` inside this folder. `build.sh` writes `build/LoomWeb.wasm`, `compiler.sh` writes `build/LoomCompile.wasm`. `shaders.mjs` writes the WebGL version of the glass shaders.

`node tools/size.mjs build/LoomWeb.wasm 1.25` prints the size of the engine and fails if it is over 1.25 MB with Brotli.

## Demo

The demo runs at [polanski13.github.io/loomen](https://polanski13.github.io/loomen/). To run it on your computer, after the build above:

```bash
tools/pack.sh
node tools/demo.mjs
node tools/serve.mjs
```

Open http://localhost:4174. The page has five scenes with their source next to them. Two of them are Loom's own screens: Controls runs unchanged, and in Motion the springs keep their own time so that each one looks different. `pack.sh` builds Loom's compiler for the Mac the first time, which takes a few minutes.

Press Edit to change a scene. The code is compiled as you type, in a separate thread. While it has a mistake, the last working picture stays and the message is shown under its line. The changed screen is kept in the address, so the link opens it as you left it, and nothing is sent to a server. An edited screen can import Loom's built-in `loom:` modules, but not other files.

## Compared with React

The same screen, a list of 1,000 rows under a glass bar, written in Loom ([inbox.loom](demo/screens/inbox.loom)) and in React 19 with plain CSS ([react.jsx](tools/versus/react.jsx)).

| | Loomen | React |
| --- | --- | --- |
| Download with Brotli | 1,333 KB | **54 KB** |
| List visible, 50 Mbps | 450 ms | **93 ms** |
| List visible, 9 Mbps | 1,800 ms | **228 ms** |
| Scrolling 40 rows, work per frame | 8.8 | **4.7** |
| Scrolling 1,000 rows, work per frame | **11.0** | 13.3 |
| Three animated dots, work per frame | 5.6 | **3.5** |
| Choosing another row out of 1,000 | **13.7** | 18.5 |
| Choosing another row out of 10,000 | **12.0** | 106 |
| Going from 1,000 to 10,000 rows | **6 ms** | 190 ms |
| Memory, 1,000 rows | 508 MB | **380 MB** |
| Memory, 10,000 rows | 487 MB | **430 MB** |

Work is in millions of processor instructions in Chrome's page and graphics processes together. Memory is the whole of those two processes. Measured on a MacBook Air M4 in Chrome at 390 × 720 points, 2x. Both pages hold 60 frames a second while scrolling. The React page uses memoised rows and `content-visibility`, and no library for long lists; with one, long lists would cost it less.

In short, React starts much faster, takes less memory and scrolls short lists for less work. Loomen creates only the rows on the screen, so a list of 10,000 costs it the same as a list of 1,000.

To repeat it, run `npm install` in `tools/versus`, then `node tools/versus/run.mjs` with `start`, `scroll`, `many` or `memory`.

## Tests

| Command | What it checks |
| --- | --- |
| `node --test engine/Devkit/web/tests/*.test.mjs demo/tests/*.test.mjs` | the page: recording, redrawing, text, pictures, the editor's keys and links |
| `tools/test-desktop.sh` | the renderer |
| `tools/test-native.sh` | the engine on a Mac |
| `tools/test-build.sh && node --stack-size=3900 tools/test-run.mjs` | the engine's tests inside WebAssembly |
| `node --stack-size=3900 tools/compiler-check.mjs` | the compiler in the browser gives the same bytes and the same messages as the one on a Mac, on every screen here and on 300 spoiled ones |
| `node tools/demo-page.mjs` | the demo page: tabs, keys, theme, resizing, seven window widths |
| `node tools/demo-edit.mjs` | the editor: changes, mistakes, keys, undo, links, random typing |
| `node tools/demo-check.mjs` | after random scrolling, clicks and keys, every picture is the same as one drawn from nothing |
| `node tools/demo-select.mjs [Night\|Day]` | selecting text with the mouse: drags, double and triple clicks, Shift, copying with keys and from the menu |
| `node tools/demo-voice.mjs [scene\|all] [Night\|Day]` | the keyboard and the screen reader tree: Tab reaches everything, Chrome hears every name, and the mouse, Enter and Space do the same |
| `node tools/demo-touch.mjs` | the demo under a finger on four phone sizes: taps, drags, flicks, edges, the slider, the field |
| `node tools/demo-webkit.mjs` | the demo in Safari's engine: random actions, editing and the same picture comparison |
| `tools/twin/run.sh` | dates, numbers and text functions give the same results as Apple's Foundation |

## Changes to Loom

The first commit is Loom exactly as published, at `dadd4589`. Everything after it is Loomen, so the history shows each change made to the engine.

## Known limits

- Whole numbers are exact up to 2^53, as in JavaScript. On a Mac they are exact up to 2^63.
- Positions and sizes use 32-bit floats.
- Tests that start processes or threads run only on a Mac.

## Licence

MIT, the same as Loom. See [LICENSE](LICENSE).
