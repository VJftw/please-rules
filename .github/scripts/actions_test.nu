# Runs every plugin's build actions, tests and runners (their scripts/*.nu)
# directly with nu, on the host platform, against small fixtures - the way a
# build system with something like Bazel's `run_binary` would run them: one
# `nu --no-config-file <script> <args...>` per action, with Please's build
# variables ($SRCS, $OUT, $TOOLS_..., ...) in its environment.
#
# Please doesn't run on Windows (yet), so CI runs this there, to check that
# the plugins don't depend on a POSIX shell or tools. First, each tool -
# including each plugin's own nu, which runs the scripts - is downloaded for
# the host platform at the plugin's default version, and checked against the
# plugin's checksum mirror, the same as the plugin itself would.
#
#   nu --no-config-file .github/scripts/actions_test.nu [<plugin>...]
#
# The launchers the plugins generate for `plz run`/`plz test` (POSIX sh, or a
# batch file on Windows) aren't run - the runner scripts they hand off to
# are, directly.

const PLUGINS = [nushell d2 opa plantuml hugo k8s terraform]

def repo []: nothing -> string {
    $env.FILE_PWD | path join .. .. | path expand
}

def is-windows []: nothing -> bool {
    $nu.os-info.name == "windows"
}

# Please's `<os>_<arch>` for the host.
def platform []: nothing -> string {
    let os = ({linux: linux, macos: darwin, windows: windows} | get $nu.os-info.name)
    let arch = ({x86_64: amd64, aarch64: arm64} | get $nu.os-info.arch)
    $"($os)_($arch)"
}

def exe []: nothing -> string {
    if (is-windows) { ".exe" } else { "" }
}

def check [condition: bool, message: string] {
    if not $condition {
        error make {msg: $"FAILED: ($message)"}
    }
    print $"  ok: ($message)"
}

# A plugin config option's DefaultValue, from <plugin>/.plzconfig.
def plz-default [plugin: string, option: string]: nothing -> string {
    open --raw (repo | path join $plugin .plzconfig)
    | parse --regex ('\[PluginConfig "' + $option + '"\][^\[]*?\nDefaultValue = "(?<value>[^"]+)"')
    | get value.0
}

# `version`'s `platform` sha256 in a generated checksum mirror file.
def mirrored-sha [file: list<string>, version: string, platform: string]: nothing -> string {
    let content = (open --raw (repo | path join ...$file))
    let block = ($content | parse --regex ('(?s)\n    "' + ($version | str replace --all "." '\.') + '": \{(?<body>.*?)\n    \}') | get body.0)
    $block | parse --regex ('"' + $platform + '": "(?<sha>[0-9a-f]{64})"') | get sha.0
}

# Where everything's downloaded, extracted and built.
def work []: nothing -> string {
    $env.ACTIONS_TEST_DIR
}

# Downloads `url` (once), checking its sha256 if `sha256` is given.
def download [url: string, sha256?: string]: nothing -> string {
    let path = (work | path join downloads ($url | url parse | get path | path basename))
    if not ($path | path exists) {
        mkdir ($path | path dirname)
        print $"  downloading ($url)"
        http get --raw $url | save --raw $path
    }
    if $sha256 != null {
        let actual = (open --raw $path | hash sha256)
        check ($actual == $sha256) $"($path | path basename)'s sha256 matches the mirror: ($sha256)"
    }
    $path
}

# Extracts a zip or tar archive - Windows' own tar handles both.
def extract [archive: string]: nothing -> string {
    let dest = (work | path join extracted ($archive | path basename))
    rm --recursive --force $dest
    mkdir $dest
    if (is-windows) or not ($archive | str ends-with ".zip") {
        ^tar -xf $archive -C $dest
    } else {
        ^unzip -q $archive -d $dest
    }
    $dest
}

# A fresh build directory, with `files` (path -> content) in it.
def build-dir [name: string, files: record = {}]: nothing -> string {
    let dir = (work | path join builds $name)
    rm --recursive --force $dir
    mkdir $dir
    for file in ($files | transpose path content) {
        let path = ($dir | path join $file.path)
        mkdir ($path | path dirname)
        $file.content | save --raw $path
    }
    $dir
}

# Copies `paths` (relative to `from`) into `dir`, at the same paths.
def copy-in [dir: string, from: string, paths: list<string>] {
    for path in $paths {
        let dest = ($dir | path join $path)
        mkdir ($dest | path dirname)
        cp ($from | path join $path) $dest
    }
}

# The nu each plugin's scripts run with: the one the plugins download
# themselves (all the same).
def nu-exe []: nothing -> string {
    $env.ACTIONS_TEST_NU
}

# Runs `script` with `args`, from `dir` (Please's build directory - $TMP_DIR
# - which relative paths are from), with `vars` in its environment.
def action [script: list<string>, args: list, dir: string, vars: record = {}] {
    let script = (repo | path join ...$script)
    with-env ({TMP_DIR: $dir} | merge $vars) {
        do { cd $dir; ^(nu-exe) --no-config-file $script ...$args }
    }
}

# The same, expecting it to fail.
def action-fails [script: list<string>, args: list, dir: string, vars: record = {}]: nothing -> bool {
    let script = (repo | path join ...$script)
    let result = (with-env ({TMP_DIR: $dir} | merge $vars) {
        do { cd $dir; ^(nu-exe) --no-config-file $script ...$args } | complete
    })
    $result.exit_code != 0
}

def "test setup" [] {
    # Every plugin's own nu is the same version, with the same hashes.
    let builds = ([d2 hugo k8s opa plantuml terraform] | each {|p| open --raw (repo | path join $p third_party nushell BUILD) } | uniq)
    check (($builds | length) == 1) "every plugin's third_party/nushell/BUILD is the same"
    let build = $builds.0
    let version = ($build | parse --regex '\n_VERSION = "(?<v>[^"]+)"' | get v.0)
    let entry = ($build | parse --regex ('"' + (platform) + '": \["(?<triple>[^"]+)", "(?<sha>[0-9a-f]{64})"\]') | get 0)
    let ext = if (is-windows) { "zip" } else { "tar.gz" }
    let archive = (download $"https://github.com/nushell/nushell/releases/download/($version)/nu-($version)-($entry.triple).($ext)" $entry.sha)
    let files = (extract $archive)
    let nu_exe = if (is-windows) { $files | path join nu.exe } else { $files | path join $"nu-($version)-($entry.triple)" nu }
    check ($nu_exe | path exists) $"the plugins' nu ($version) is at ($nu_exe)"

    # Every plugin with a launcher has the same launcher generator.
    let launchers = ([hugo k8s nushell terraform] | each {|p| open --raw (repo | path join $p scripts launcher.nu) } | uniq)
    check (($launchers | length) == 1) "every plugin's scripts/launcher.nu is the same"
    $nu_exe
}

def "test launcher" [] {
    let dir = (build-dir launcher)
    let spec = {
        plugin: test
        exe: {rt: "nu/nu", repo: "/home/me/repo/plz-out/bin/nu/nu"}
        args: ["--no-config-file", {rt: "scripts/runner.nu", repo: "plz-out/gen/scripts/runner.nu"}, "@base", "@mode"]
        staged: [launcher cwd]
    }
    action [terraform scripts launcher.nu] [($spec | to json)] $dir {OUT: launcher.sh}
    let sh = (open --raw ($dir | path join launcher.sh))
    check ($sh | str starts-with "#!/bin/sh\n") "a sh launcher"
    check ($sh | str contains `exec "$base"/'plz-out/bin/nu/nu' '--no-config-file' "$base"/'plz-out/gen/scripts/runner.nu' "$base" 'repo' "$@"`) "its repo command, with an absolute path made relative"
    check ($sh | str contains `if [ -e "$base"/'scripts/runner.nu' ]; then`) "its staged probe"

    action [terraform scripts launcher.nu] [($spec | to json)] $dir {OUT: launcher.bat}
    let bat = (open --raw ($dir | path join launcher.bat))
    check ($bat | str starts-with "@echo off\r\n") "a batch launcher"
    check ($bat | str contains `"%base%\plz-out\bin\nu\nu" "--no-config-file" "%base%\plz-out\gen\scripts\runner.nu" "%base%" "repo" %*`) "its repo command"
    check ($bat | str contains `if exist "%base%\scripts\runner.nu" goto staged`) "its staged probe"

    action [terraform scripts launcher.nu] [write "some content"] $dir {OUT: written.txt}
    check ((open --raw ($dir | path join written.txt)) == "some content") "launcher.nu write"
}

def "test nushell" [] {
    let version = (plz-default nushell tool_version)
    let triple = ({linux_amd64: x86_64-unknown-linux-musl, linux_arm64: aarch64-unknown-linux-musl, darwin_amd64: x86_64-apple-darwin, darwin_arm64: aarch64-apple-darwin, windows_amd64: x86_64-pc-windows-msvc, windows_arm64: aarch64-pc-windows-msvc} | get (platform))
    let ext = if (is-windows) { "zip" } else { "tar.gz" }
    download $"https://github.com/nushell/nushell/releases/download/($version)/nu-($version)-($triple).($ext)" (mirrored-sha [nushell build_defs versions.build_defs] $version (platform)) | ignore

    # A repository with a nu_binary's script, a library it `use`s relative
    # to the root, and a data file it finds with runfiles.nu - with
    # runfiles.nu itself where Please puts it.
    let files = {
        "app/hello.nu": "use lib/shout.nu\nuse runfiles.nu\ndef main [name: string] { print $\"(shout $name) (open (runfiles rlocation app/data.txt) | str trim)\" }\n"
        "lib/shout.nu": "export def main [s: string] { $s | str uppercase }\n"
        "app/data.txt": "from data\n"
    }
    let root = (build-dir nushell-repo $files)
    copy-in ($root | path join plz-out gen nushell) (repo | path join nushell) [runfiles/runfiles.nu]
    let runner = (repo | path join nushell scripts runner.nu)
    let out = (^(nu-exe) --no-config-file $runner repo $root ($root | path join app hello.nu) ($root | path join plz-out gen nushell runfiles runfiles.nu) vj)
    check ($out == "VJ from data") "runner.nu runs a nu_binary from the repository"

    # The same, staged.
    let staged = (build-dir nushell-staged $files)
    copy-in $staged (repo | path join nushell) [runfiles/runfiles.nu]
    let out = (^(nu-exe) --no-config-file $runner staged $staged ($staged | path join app hello.nu) ($staged | path join runfiles runfiles.nu) vj)
    check ($out == "VJ from data") "runner.nu runs a staged nu_binary"
}

def "test d2" [] {
    let version = (plz-default d2 tool_version)
    let os_arch = ({linux_amd64: linux-amd64, linux_arm64: linux-arm64, darwin_amd64: macos-amd64, darwin_arm64: macos-arm64, windows_amd64: windows-amd64, windows_arm64: windows-arm64} | get (platform))
    let archive = (download $"https://github.com/d2lang/d2/releases/download/v($version)/d2-v($version)-($os_arch).tar.gz" (mirrored-sha [d2 build_defs versions.build_defs] $version (platform)))
    let dir = (build-dir d2-tool)
    action [d2 scripts d2.nu] [copy-file $"d2-v($version)/bin/d2(exe)"] $dir {SRCS: (extract $archive), OUT: $"d2(exe)"}
    let d2 = ($dir | path join $"d2(exe)")
    check ((^$d2 --version | str trim) == $"v($version)") $"copy-file: d2 ($version) runs"

    let dir = (build-dir d2-render {"pkg/hello.d2": "a -> b\n"})
    action [d2 scripts d2.nu] [render svg --layout dagre --theme 0] $dir {SRCS: pkg/hello.d2, OUT: pkg/hello.svg, TOOLS_D2: $d2}
    check ((open --raw ($dir | path join pkg hello.svg)) =~ "<svg") "render: an svg"

    let dir = (build-dir d2-fmt {"pkg/good.d2": "a -> b\n", "pkg/bad.d2": "a->b\n"})
    action [d2 scripts d2.nu] [fmt-check] $dir {DATA: pkg/good.d2, TOOLS_D2: $d2}
    check true "fmt-check: passes a formatted file"
    check (action-fails [d2 scripts d2.nu] [fmt-check] $dir {DATA: "pkg/good.d2 pkg/bad.d2", TOOLS_D2: $d2}) "fmt-check: fails an unformatted one"
}

def "test opa" [] {
    let version = (plz-default opa tool_version)
    let asset = ({linux_amd64: opa_linux_amd64_static, linux_arm64: opa_linux_arm64_static, darwin_amd64: opa_darwin_amd64, darwin_arm64: opa_darwin_arm64, windows_amd64: opa_windows_amd64.exe} | get (platform))
    let download = (download $"https://github.com/open-policy-agent/opa/releases/download/v($version)/($asset)" (mirrored-sha [opa build_defs versions.build_defs] $version (platform)))
    let opa = (work | path join bin $"opa(exe)")
    mkdir ($opa | path dirname)
    cp $download $opa
    if not (is-windows) { ^chmod +x $opa }

    let policy = [policy/authz.rego policy/authz_test.rego policy/input.json]
    let dir = (build-dir opa)
    copy-in $dir (repo | path join opa examples) $policy
    action [opa scripts opa.nu] [build --revision rev1] $dir {SRCS: "policy/authz.rego policy/authz_test.rego", OUT: bundle.tar.gz, TOOLS_OPA: $opa}
    check (($dir | path join bundle.tar.gz) | path exists) "build: a bundle"

    action [opa scripts opa.nu] [eval --format json --fail "data.authz.allow = true"] $dir {SRCS_SRCS: policy/authz.rego, SRCS_INPUT: policy/input.json, OUT: allow.json, TOOLS_OPA: $opa}
    check ((open ($dir | path join allow.json) | get result | length) == 1) "eval: a result"
    check (action-fails [opa scripts opa.nu] [eval --format json --fail "data.authz.allow = false"] $dir {SRCS_SRCS: policy/authz.rego, SRCS_INPUT: policy/input.json, OUT: deny.json, TOOLS_OPA: $opa}) "eval --fail: fails an undefined result"

    action [opa scripts opa.nu] [test -v] $dir {DATA: "policy/authz.rego policy/authz_test.rego", TOOLS_OPA: $opa}
    check true "test: passes"
}

def "test plantuml" [] {
    let version = (plz-default plantuml tool_version)
    let jar = (download $"https://repo1.maven.org/maven2/net/sourceforge/plantuml/plantuml/($version)/plantuml-($version).jar" (open --raw (repo | path join plantuml build_defs versions.build_defs) | parse --regex ('"' + ($version | str replace --all "." '\.') + '": "(?<sha>[0-9a-f]{64})"') | get sha.0))

    let java_build = (open --raw (repo | path join plantuml third_party java BUILD))
    let jdk_version = ($java_build | parse --regex '\n_JDK_VERSION = "(?<v>[^"]+)"' | get v.0)
    let jdk = ($java_build | parse --regex ('"' + (platform) + '": \("(?<suffix>[^"]+)", "(?<sha>[0-9a-f]{64})"\)') | get 0)
    let ext = if (is-windows) { "zip" } else { "tar.gz" }
    let tag = ($jdk_version | str replace "_" "%2B")
    let archive = (download $"https://github.com/adoptium/temurin25-binaries/releases/download/jdk-($tag)/OpenJDK25U-jdk_($jdk.suffix)_hotspot_($jdk_version).($ext)" $jdk.sha)
    let home = ((extract $archive) | path join $"jdk-($jdk_version | str replace '_' '+')")
    let home = if ($nu.os-info.name == "macos") { $home | path join Contents Home } else { $home }
    let java = ($home | path join bin $"java(exe)")
    check ($java | path exists) "the JDK's java"

    let dir = (build-dir plantuml)
    copy-in $dir (repo | path join plantuml examples) [themed.puml theme.iuml theme_colors.iuml]
    action [plantuml scripts plantuml.nu] [render svg -Djava.awt.headless=true -XX:-UsePerfData] $dir {SRCS: themed.puml, OUT: out/themed.svg, TOOLS_JAVA: $java, TOOLS_JAR: $jar}
    check ((open --raw ($dir | path join out themed.svg)) =~ "<svg") "render: an svg, with its !includes"
}

def hugo-archive []: nothing -> record {
    let version = (plz-default hugo tool_version)
    let os_arch = ({linux_amd64: linux-amd64, linux_arm64: linux-arm64, windows_amd64: windows-amd64} | get (platform))
    let ext = if (is-windows) { "zip" } else { "tar.gz" }
    {
        version: $version
        path: (download $"https://github.com/gohugoio/hugo/releases/download/v($version)/hugo_extended_($version)_($os_arch).($ext)" (mirrored-sha [hugo build_defs versions.build_defs] $version (platform)))
    }
}

def "test hugo" [] {
    let archive = (hugo-archive)
    let dir = (build-dir hugo-tool)
    action [hugo scripts hugo.nu] [copy-file $"hugo(exe)"] $dir {SRCS: (extract $archive.path), OUT: $"hugo(exe)"}
    let hugo = ($dir | path join $"hugo(exe)")
    check (^$hugo version | str contains $"v($archive.version)") $"copy-file: hugo ($archive.version) runs"

    let site = [site/hugo.toml site/content/posts/hello.md site/layouts/_default/list.html site/layouts/_default/single.html site/layouts/index.html]
    let dir = (build-dir hugo-site {"site/static/extra/hello.txt": "generated\n"})
    copy-in $dir (repo | path join hugo examples) $site
    action [hugo scripts hugo.nu] [build site --environment production] $dir {SRCS: ($site | append site/static/extra | str join " "), OUT: public, TOOLS_HUGO: $hugo}
    check (($dir | path join public index.html) | path exists) "build: a site"
    check (($dir | path join public extra hello.txt) | path exists) "build: with a directory src's contents"

    # The preview runner, against a repository: the site's own files, and
    # another rule's directory output in plz-out.
    let root = (build-dir hugo-repo {"plz-out/gen/site/static/extra/hello.txt": "generated\n"})
    copy-in $root (repo | path join hugo examples) $site
    let config = ($root | path join plz-out gen site public_hugo.json)
    {
        hugo: {rt: "unused", repo: $hugo}
        site: site
        label: "site:public_hugo"
        srcs: $site
        gen: ["plz-out/gen/site/static/extra"]
    } | to json | save --force $config
    let out = ($root | path join preview)
    ^(nu-exe) --no-config-file (repo | path join hugo scripts preview.nu) $root repo $config --destination $out
    check (($out | path join index.html) | path exists) "preview.nu: renders the staged site"
    check (($out | path join extra hello.txt) | path exists) "preview.nu: with another rule's output"
}

def "test k8s" [] {
    let p = (platform)
    let ext = if (is-windows) { "zip" } else { "tar.gz" }
    let versions = {kustomize: (plz-default k8s kustomize_version), helm: (plz-default k8s helm_version), kubectl: (plz-default k8s kubectl_version)}

    let kustomize_archive = (download $"https://github.com/kubernetes-sigs/kustomize/releases/download/kustomize/v($versions.kustomize)/kustomize_v($versions.kustomize)_($p).($ext)" (mirrored-sha [k8s build_defs kustomize_versions.build_defs] $versions.kustomize $p))
    let dir = (build-dir k8s-kustomize)
    action [k8s scripts k8s.nu] [copy-file $"kustomize(exe)"] $dir {SRCS: (extract $kustomize_archive), OUT: $"kustomize(exe)"}
    let kustomize = ($dir | path join $"kustomize(exe)")
    check (^$kustomize version | str contains $versions.kustomize) "copy-file: kustomize runs"

    let dash = ($p | str replace "_" "-")
    let helm_archive = (download $"https://get.helm.sh/helm-v($versions.helm)-($dash).($ext)" (mirrored-sha [k8s build_defs helm_versions.build_defs] $versions.helm $p))
    let dir = (build-dir k8s-helm)
    action [k8s scripts k8s.nu] [copy-file $"($dash)/helm(exe)"] $dir {SRCS: (extract $helm_archive), OUT: $"helm(exe)"}
    let helm = ($dir | path join $"helm(exe)")
    check (^$helm version --short | str contains $versions.helm) "copy-file: helm runs"

    let os_arch = ($p | split row "_")
    download $"https://dl.k8s.io/release/v($versions.kubectl)/bin/($os_arch.0)/($os_arch.1)/kubectl(exe)" (mirrored-sha [k8s build_defs kubectl_versions.build_defs] $versions.kubectl $p) | ignore

    let examples = (repo | path join k8s examples)
    let dir = (build-dir k8s-render)
    copy-in $dir $examples [chart/Chart.yaml chart/values.yaml chart/templates/deployment.yaml chart_kustomize/kustomization.yaml base/deployment.yaml base/kustomization.yaml]
    {replicaCount: 3} | to yaml | save ($dir | path join extra-values.yaml)
    action [k8s scripts k8s.nu] [helm-template hello-example chart --include-crds --set image.tag=v2] $dir {SRCS_VALUES: extra-values.yaml, OUT: hello.yaml, TOOLS_HELM: $helm}
    let rendered = (open --raw ($dir | path join hello.yaml))
    check ($rendered =~ "kind: Deployment") "helm-template: renders the chart"
    check ($rendered =~ "replicas: 3") "helm-template: with -f values"

    let resources = ({"rendered.yaml": ($dir | path join hello.yaml)} | to json)
    action [k8s scripts k8s.nu] [kustomize-build chart_kustomize LoadRestrictionsNone $resources] $dir {OUT: hello_prod.yaml, TOOLS_KUSTOMIZE: $kustomize}
    check ((open --raw ($dir | path join hello_prod.yaml)) =~ "namespace: hello-prod") "kustomize-build: with a resource copied in"

    action [k8s scripts k8s.nu] [manifests] $dir {SRCS: "base/deployment.yaml chart", OUT: manifests}
    check (($dir | path join manifests base deployment.yaml) | path exists) "manifests: a file, at its path"
    check (($dir | path join manifests Chart.yaml) | path exists) "manifests: a directory's contents"
}

def "test terraform" [] {
    let p = (platform)
    let version = "1.6.0"
    let archive = (download $"https://releases.hashicorp.com/terraform/($version)/terraform_($version)_($p).zip" (mirrored-sha [terraform build_defs versions.build_defs] $version $p))
    let dir = (build-dir terraform-toolchain)
    action [terraform scripts tools.nu] [copy-file $"terraform(exe)"] $dir {SRCS: (extract $archive), OUT: $"terraform_($version)/terraform(exe)"}
    let terraform = ($dir | path join $"terraform_($version)" $"terraform(exe)")
    check (^$terraform version | str contains $version) "tools.nu copy-file: terraform runs"

    let provider_archive = (download $"https://releases.hashicorp.com/terraform-provider-random/3.6.0/terraform-provider-random_3.6.0_($p).zip")
    let dir = (build-dir terraform-provider)
    action [terraform scripts tools.nu] [copy-dir $"registry.terraform.io/hashicorp/random/3.6.0/($p)"] $dir {SRCS: (extract $provider_archive), OUT: random}
    let provider = ($dir | path join random)
    check (($provider | path join registry.terraform.io hashicorp random 3.6.0 $p) | path exists) "tools.nu copy-dir: a provider mirror"

    action [terraform scripts tools.nu] [place-file $"local/acme/thing/0.1.0/($p)/terraform-provider-thing_v0.1.0(exe)"] $dir {SRCS: $terraform, OUT: thing}
    check (($dir | path join thing local acme thing 0.1.0 $p $"terraform-provider-thing_v0.1.0(exe)") | path exists) "tools.nu place-file: a local provider"

    # A registry module (already extracted).
    let dir = (build-dir terraform-registry-module {"files/main.tf": "variable \"name\" {}\noutput \"id\" { value = \"label-${var.name}\" }\n"})
    let spec = {source: "registry.terraform.io/acme/label/null", version: "1.0.0", files: files, nested: {}}
    action [terraform scripts build_registry_module.nu] [($spec | to json)] $dir {OUT: label}
    let label = ($dir | path join label)
    check ((open ($label | path join module.json) | get source) == $spec.source) "build_registry_module.nu: module.json"

    # A module using it and the provider, validated.
    let main = "terraform {\n  required_providers {\n    random = {\n      source  = \"hashicorp/random\"\n      version = \"3.6.0\"\n    }\n  }\n}\n\nmodule \"label\" {\n  source  = \"acme/label/null\"\n  version = \"1.0.0\"\n  name    = \"x\"\n}\n\nresource \"random_pet\" \"this\" {\n  prefix = module.label.id\n}\n"
    let dir = (build-dir terraform-module {"root/main.tf": $main})
    let spec = {
        label: "//root:root"
        own_relpath: root
        srcs: [root/main.tf]
        deps: {}
        dep_sources: {}
        registry_modules: {label: $label}
        providers: [$provider]
        validate: true
    }
    # No network, so the provider can only come from the mirror - Terraform
    # just warns about a CLI config it can't parse, and falls back to the
    # registry.
    let offline = {HTTPS_PROXY: "http://127.0.0.1:9", HTTP_PROXY: "http://127.0.0.1:9"}
    action [terraform scripts build_module.nu] [($spec | to json)] $dir ({OUT: root_module, TOOLS_TERRAFORM: $terraform} | merge $offline)
    let module = ($dir | path join root_module)
    check (($module | path join tree root main.tf) | path exists) "build_module.nu: validates a module"

    # The runner, planning it.
    let config = ($dir | path join root.tfroot.json)
    let paths = {|path| {rt: "unused", repo: $path} }
    {
        label: "//root:root", name: root, package: root, version: $version
        terraform: (do $paths $terraform)
        module: (do $paths $module)
        providers: [(do $paths $provider)]
        script: null
        env: {TF_IN_AUTOMATION: "1"}
        env_labels: {}
    } | to json | save --force $config
    let plan = (with-env $offline { ^(nu-exe) --no-config-file (repo | path join terraform scripts runner.nu) $dir repo $config plan -input=false -no-color })
    check ($plan =~ "random_pet.this will be created") "runner.nu: plans a root"
}

def main [...plugins: string] {
    let plugins = if ($plugins | is-empty) { $PLUGINS } else { $plugins }
    let work = ($env.ACTIONS_TEST_DIR? | default ($env.RUNNER_TEMP? | default (if (is-windows) { $env.TEMP } else { "/tmp" }) | path join plz-actions-test))
    $env.ACTIONS_TEST_DIR = $work
    mkdir $work
    print $"(platform): in ($work)"

    print "setup"
    $env.ACTIONS_TEST_NU = (test setup)
    print "launcher"
    test launcher
    for plugin in $plugins {
        print $plugin
        match $plugin {
            nushell => { test nushell }
            d2 => { test d2 }
            opa => { test opa }
            plantuml => { test plantuml }
            hugo => { test hugo }
            k8s => { test k8s }
            terraform => { test terraform }
        }
    }
    print "all passed"
}
