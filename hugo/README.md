# hugo

A [Please](https://please.build) plugin for building [Hugo](https://gohugo.io/) static sites (`hugo_site`), with a runnable `hugo` for live local previews.

By default it downloads Hugo (the `extended` build before 0.170.0, which [removed it](#hugo-0170-and-the-extended-build) in favour of the standard one) from [GitHub Releases](https://github.com/gohugoio/hugo/releases), so it doesn't need to be installed.

## Usage

See the [root README](../README.md#using-a-plugin) for loading it with `plugin_repo` - in `.plzconfig`:

```ini
[Please]
PluginRepo = https://github.com/{owner}/{plugin}/archive/{revision}.zip
PluginRepo = https://github.com/VJftw/please-rules/releases/download/{plugin}-v{revision}/{plugin}-v{revision}.tar

[Plugin "hugo"]
Target = //third_party/plugins:hugo
```

and in `third_party/plugins/BUILD`:

```python
plugin_repo(
    name = "hugo",
    owner = "VJftw",
    revision = "<version>",
    hashes = ["<sha256 from registry/plugins/hugo/<version>/source.json>"],
)
```

Then, in the `BUILD` file next to your site's `hugo.toml`:

```python
subinclude("///hugo//build_defs:hugo")

hugo_site(
    name = "public",
    config = "hugo.toml",
    srcs = glob(["content/**", "layouts/**", "static/**", "assets/**"]),
    minify = True,
)
```

```console
$ plz build //site:public                      # plz-out/gen/site/public/
$ plz run //site:public_hugo -- server        # live-reloading preview
```

## Rules

- **`hugo_site`**: renders the site into a directory, `<name>/` (or `out`), via `hugo --source <dir of config> --destination <out> --noBuildLock`. `srcs` must list every file the site needs (content, layouts, static, assets, data, i18n, archetypes, themes...). They're copied (dereferencing symlinks, which Hugo's walkers skip) into a scratch directory first. `base_url` (`--baseURL`), `environment` (`--environment`, default `production` - set explicitly, so an ambient `HUGO_ENVIRONMENT` can't change the output), `minify` (`--minify`) and `extra_args` are passed through.

  It also defines **`<name>_hugo`**, which runs the plugin's `hugo` against the same site - e.g. `plz run //site:public_hugo -- server` for a live-reloading preview, or any other one-off subcommand. It builds the site's other rules' outputs first, then stages the site in a temporary directory: the site's own top-level directories and config are symlinked to your source tree, so editing them live-reloads (and `hugo new` writes to your real files), and other rules' outputs - e.g. rendered diagrams - are copied in. A top-level directory that holds any of those outputs is copied as a whole instead, so its source files don't live-reload, and changed outputs need the runner run again.
- **`hugo_tool`**: downloads Hugo for the host platform (Linux amd64/arm64, macOS's universal `.pkg` - unpacked with `pkgutil` - and Windows amd64 and arm64 - the extended builds before 0.170.0 have no Windows arm64). Used for the default `Tool`, and can be used directly to provide your own - a different `version`/`variant`, your own `hashes`, or a `url_template` (with `{version}` and `{asset}` placeholders) for a mirror.

## Generated files and directories

`srcs` can include other rules' outputs, not just source files. Each one is
placed at its path relative to the repository root, the same as a source
file, and a directory output is copied with everything in it. For example,
a rendered diagram goes wherever its rule writes it, and a downloaded library
can be extracted into a directory under `static/`:

```python
# reveal.js's dist/ directory, from its npm package, at static/reveal/.
remote_file(
    name = "revealjs_package",
    url = "https://registry.npmjs.org/reveal.js/-/reveal.js-6.0.2.tgz",
    hashes = ["sha256: ..."],
)

genrule(
    name = "revealjs",
    srcs = [":revealjs_package"],
    outs = ["static/reveal"],
    cmd = 'mkdir "$TMP_DIR/x" && tar -xzf "$SRC" -C "$TMP_DIR/x" package/dist && mv "$TMP_DIR/x/package/dist" "$OUT"',
)

hugo_site(
    name = "public",
    config = "hugo.toml",
    srcs = glob(["content/**", "layouts/**"]) + [
        ":revealjs",
        "//slides/diagrams",  # plantuml_diagram and d2_diagram outputs
    ],
)
```

An output that isn't already in one of Hugo's own directories can be served
from anywhere with a [module mount](https://gohugo.io/configuration/module/#mounts)
in `hugo.toml`.
`examples/slides/` is a complete example: reveal.js slide decks written in
Markdown (each `---` starts a new slide), with [plantuml](../plantuml) and
[d2](../d2) diagrams.

## Configuration

| Key           | Default                   | Description |
| ------------- | ------------------------- | ----------- |
| `Tool`        | `//third_party/hugo:hugo` | The `hugo` executable: a build target, or a command on the host's PATH. |
| `ToolVersion` | newest mirrored           | The Hugo version the default `Tool` downloads. |
| `ToolVariant` | `extended`                | Which build the default `Tool` downloads: `extended`, `hugo`, `extended_withdeploy` or `withdeploy`. |
| `Nushell`     | `//third_party/nushell:nu\|nu` | The `nu` the plugin's build actions and `<name>_hugo` run with - see [Windows](../README.md#windows). Defaults to a Nushell the plugin downloads itself. |

The default variant's checksums for every Hugo release are in the plugin's mirror, `build_defs/versions.build_defs` - see [Checksum mirrors](../README.md#checksum-mirrors) (`cd .github && plz run //scripts:mirror -- hugo`). The default version is the newest release in the mirror, and moves to each new release as it's mirrored - set it yourself to stay on a version. Other variants are downloaded unverified unless you give `hugo_tool` `hashes`.

### Hugo 0.170 and the extended build

Hugo 0.170.0 removed the `extended` build: there's one Hugo binary, without LibSass (Sass needs [Dart Sass](https://gohugo.io/functions/css/sass/#dart-sass)). So from that version `extended` downloads the standard archive, and `extended_withdeploy` the `withdeploy` one. Upstream still publishes `hugo_extended_*` copies of some Linux and Windows archives, but none for macOS.

## Testing

[`examples/`](./examples) is a separate Please repository that consumes this plugin from this checkout via `subrepo(name = "hugo", path = "..", plugin = True)`. `site/` renders a small site and checks its pages. `slides/` is a site
of reveal.js decks with PlantUML and D2 diagrams (see above), loading the
plantuml and d2 plugins from this checkout too:

```console
$ cd examples && plz test //...
```

## Layout

- `.plzconfig` - the plugin definition and its configuration options.
- `VERSION` - the plugin's current version.
- `build_defs/hugo.build_defs` - `hugo_site` and `hugo_tool`.
- `build_defs/versions.build_defs` - the generated checksum mirror.
- `scripts/` - the build actions (`hugo.nu`), `<name>_hugo`'s runner (`preview.nu`) and the generator for its launcher (`launcher.nu`), run with `Nushell`.
- `third_party/hugo/BUILD` - the default `Tool`: a `hugo_tool` at `ToolVersion`/`ToolVariant`.
- `third_party/nushell/BUILD` - the default `Nushell`.
- `examples/` - an example repository, used for testing (see above).
