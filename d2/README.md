# d2

A [Please](https://please.build) plugin for rendering [D2](https://d2lang.com/) diagrams (`d2_diagram`), with shared, importable D2 files (`d2_library`) and a formatting check (`d2_fmt_test`).

By default it downloads D2 itself from [GitHub Releases](https://github.com/d2lang/d2/releases) - a single static binary, which renders every format here (including PNG and PDF) without a browser or network access - so it doesn't need to be installed.

## Usage

See the [root README](../README.md#using-a-plugin) for loading it with `plugin_repo` - in `.plzconfig`:

```ini
[Please]
PluginRepo = https://github.com/{owner}/{plugin}/archive/{revision}.zip
PluginRepo = https://github.com/VJftw/please-rules/releases/download/{plugin}-v{revision}/{plugin}-v{revision}.tar

[Plugin "d2"]
Target = //third_party/plugins:d2
```

and in `third_party/plugins/BUILD`:

```python
plugin_repo(
    name = "d2",
    owner = "VJftw",
    revision = "<version>",
    hashes = ["<sha256 from registry/plugins/d2/<version>/source.json>"],
)
```

Then, in a `BUILD` file next to your diagrams:

```python
subinclude("///d2//build_defs:d2")

d2_diagram(
    name = "architecture",
    src = "architecture.d2",
    layout = "elk",
)

d2_fmt_test(
    name = "fmt_test",
    srcs = ["architecture.d2"],
)
```

```console
$ plz build //docs:architecture
$ plz test //docs:fmt_test
```

## Rules

- **`d2_diagram`**: `d2 --layout <layout> --theme <theme> [flags...] <src> <out>` - renders `src` to `<src's basename>.<format>` (or `out`). `format` is one of `svg` (the default), `png`, `pdf`, `pptx`, `gif` or `txt` (ASCII art). `layout`, `theme`, `dark_theme`, `sketch`, `pad` and `target` are D2's own flags of the same names, and `args` passes any others. Imports (`...@file`, `x: @file`) are resolved relative to `src`, as when running D2 directly - list the files or `d2_library` rules it imports in `deps`.
- **`d2_library`**: a set of D2 files for diagrams (and other libraries) to import - e.g. shared classes, variables or styles - listed in their `deps`. Its own `deps` are exported, so a diagram only needs to list the libraries it imports directly.
- **`d2_fmt_test`**: `d2 fmt --check <srcs...>` as a Please test, passing iff every file is formatted the way `d2 fmt` would format it. `srcs` can include `d2_library` rules, checking their files (and their deps') too.
- **`d2_tool`**: downloads D2 for the host platform (Linux, macOS and Windows, amd64 and arm64). Used for the default `Tool`, and can be used directly to provide your own - a different `version`, your own `hashes`, or a `url_template` (with `{version}` and `{asset}` placeholders) for a mirror.

A PDF's bytes differ from one render to the next (D2 embeds the time it was rendered); every other format is reproducible.

## Configuration

| Key             | Default               | Description |
| --------------- | --------------------- | ----------- |
| `Tool`          | `//third_party/d2:d2` | The `d2` executable: a build target, or a command on the host's PATH. |
| `ToolVersion`   | newest mirrored       | The D2 version the default `Tool` downloads. |
| `DefaultFormat` | `svg`                 | `d2_diagram`'s default `format`. |
| `DefaultLayout` | `dagre`               | `d2_diagram`'s default `layout` - e.g. `dagre` or `elk`. |
| `DefaultTheme`  | `0`                   | `d2_diagram`'s default `theme`, as an ID or name - see `d2 themes`. |
| `Nushell`       | `//third_party/nushell:nu\|nu` | The `nu` the plugin's build actions and tests run with - see [Windows](../README.md#windows). Defaults to a Nushell the plugin downloads itself. |

Every D2 release from 0.8.2 (the first to publish a `SHA256SUMS` file) has its checksums in the plugin's mirror, `build_defs/versions.build_defs` - see [Checksum mirrors](../README.md#checksum-mirrors) (`cd .github && plz run //scripts:mirror -- d2`). The default version is the newest release in the mirror, and moves to each new release as it's mirrored - set it yourself to stay on a version. For an older version, give `d2_tool` its `hashes`.

## Testing

[`examples/`](./examples) is a separate Please repository that consumes this plugin from this checkout via `subrepo(name = "d2", path = "..", plugin = True)`. It renders a diagram to every format but GIF and PPTX, renders another that imports a `d2_library` (which imports another), checks the outputs and checks every file's formatting:

```console
$ cd examples && plz test //...
```

## Layout

- `.plzconfig` - the plugin definition and its configuration options.
- `VERSION` - the plugin's current version.
- `build_defs/d2.build_defs` - `d2_diagram`, `d2_library`, `d2_fmt_test` and `d2_tool`.
- `build_defs/versions.build_defs` - the generated checksum mirror.
- `scripts/d2.nu` - the build actions and tests, run with `Nushell`.
- `third_party/d2/BUILD` - the default `Tool`: a `d2_tool` at `ToolVersion`.
- `third_party/nushell/BUILD` - the default `Nushell`.
- `examples/` - an example repository, used for testing (see above).
