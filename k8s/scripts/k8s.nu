# The k8s plugin's build actions, run with the plugin's nu - reading Please's
# build variables from the environment:
#
#   k8s.nu copy-file <path>
#       $SRCS/<path> (in an extracted archive) as $OUT
#   k8s.nu kustomize-build <dir> <load restrictor> <resources>
#       renders the kustomization in <dir> with $TOOLS_KUSTOMIZE into $OUT,
#       after copying in <resources> (JSON: each file's path relative to <dir>,
#       to where it is)
#   k8s.nu helm-template <args>
#       renders a chart with `$TOOLS_HELM template <args>` - and `-f` for each
#       of $SRCS_VALUES - into $OUT
#   k8s.nu manifests
#       copies $SRCS into the directory $OUT, at their paths - or a
#       directory's contents, merged in

def main [] {
    error make {msg: "usage: k8s.nu <copy-file|kustomize-build|helm-template|manifests> ..."}
}

def paths [var: string]: nothing -> list<string> {
    $env | get --optional $var | default "" | split row " " | where $it != ""
}

# Copies everything in directory `src` - hidden files included - into
# `dest` (created if needed) as real files and directories, following
# symlinks anywhere in it: the built-in `cp -r` would keep them as symlinks.
def copy-contents [src: string, dest: string] {
    let src = ($src | path expand)
    mkdir $dest
    for entry in (do { cd $src; glob --follow-symlinks "**/*" }) {
        let target = ($dest | path join ($entry | path relative-to $src))
        if ($entry | path expand | path type) == "dir" {
            mkdir $target
        } else {
            mkdir ($target | path dirname)
            cp $entry $target
        }
    }
}

def "main copy-file" [path: string] {
    cp ($env.SRCS | path join $path) $env.OUT
}

def "main kustomize-build" [dir: string, load_restrictor: string, resources: string] {
    # Copied into the build's own (writable) directory, not the source tree.
    for resource in ($resources | from json | transpose path src) {
        let dest = ($dir | path join $resource.path)
        mkdir ($dest | path dirname)
        cp $resource.src $dest
    }
    ^$env.TOOLS_KUSTOMIZE build $dir --output $env.OUT --load-restrictor $load_restrictor
}

def --wrapped "main helm-template" [...args] {
    # Helm's own config/cache/data directories, out of the way of (and not
    # depending on) the user's.
    let helm = ($env.TMP_DIR | path join .helm)
    with-env {
        HELM_CACHE_HOME: ($helm | path join cache)
        HELM_CONFIG_HOME: ($helm | path join config)
        HELM_DATA_HOME: ($helm | path join data)
    } {
        ^$env.TOOLS_HELM template ...$args ...(paths SRCS_VALUES | each {|f| [-f $f] } | flatten) o> $env.OUT
    }
}

def "main manifests" [] {
    mkdir $env.OUT
    for src in (paths SRCS) {
        if ($src | path expand | path type) == "dir" {
            copy-contents $src $env.OUT
        } else {
            let dest = ($env.OUT | path join $src)
            mkdir ($dest | path dirname)
            cp $src $dest
        }
    }
}
