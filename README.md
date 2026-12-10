# c4-excalidraw

Convert **LikeC4** (`.c4`) and **Structurizr** (`.dsl`) C4 models into **Excalidraw** (`.excalidraw`) diagrams — written in pure **MoonBit** (Native & JS targets).

## Features

- **LikeC4 DSL (`.c4`)** & **Structurizr DSL (`.dsl`)** parsers
- **Canonical C4 IR** with view resolution (`include *`, scoped views, tag styles)
- **Pure MoonBit Layout Engine** (hierarchical layered layout, `TB`/`LR` directions, crossing minimization, compound/group bounding boxes)
- **Excalidraw v2 Emitter** with C4 color palette, bound text labels (`containerId`), and bound arrows (`startBinding` / `endBinding`)

## Install

### Precompiled binary via [moon-binstall](https://github.com/f4ah6o/moon-binstall)

```bash
moon binstall f4ah6o/c4-excalidraw
```

## Usage

### Build & Run (Native / JS)

```bash
# Check & test
moon check
moon test

# Build native CLI
moon build --target native
./_build/native/debug/build/cmd/main/main.exe examples/sample.c4 -o ./out

# Build JS target
moon build --target js
```

### CLI Options

```text
c4-excalidraw <input-file> [options]

Options:
  -o, --out <dir>          Output directory (default: current directory)
  --view <id>              Render only the specified view ID
  --format <fmt>           Input format: auto | likec4 | structurizr (default: auto)
  -h, --help               Show this help message
```

### Library API

```moonbit
let result = @lib.convert_likec4(source)
let result2 = @lib.convert_structurizr(source, view_filter=Some("Containers"))
```
