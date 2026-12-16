# A hugo_site's `<name>_hugo` (`plz run`) entry point, run by its launcher
# (see launcher.nu) with the plugin's nu:
#
#   preview.nu <root> repo <config> <args...>
#
# where <root> is the repository root, and <config> (written at build time)
# lists the site's files: its source files, relative to <root>, and other
# rules' outputs (each `$(out_locations ...)`, under plz-out).
#
# Stages the site in a temporary directory, then runs hugo against it with
# `args` - e.g. `server` for a live-reloading preview. Hugo skips symlinked
# files, but follows symlinked directories, so:
#
# - Each of the site's own top-level directories (and its config) is
#   symlinked to the source tree, so editing them live-reloads and `hugo new`
#   writes to the real files. (On Windows, a directory is a junction instead,
#   which needs no special privileges - and the config is copied.)
# - Other rules' outputs (e.g. rendered diagrams, or a downloaded library's
#   directory) are copied in, dereferencing any symlinks.
# - A top-level directory holding any of those outputs is copied as a whole
#   instead, so its source files don't live-reload. Changed outputs need the
#   runner run again (which rebuilds them).

def is-windows []: nothing -> bool {
    $nu.os-info.name == "windows"
}

def is-absolute [path: string]: nothing -> bool {
    $path =~ '^([A-Za-z]:)?[/\\]'
}

# A path from the config, `/`-separated: relative to the repository root -
# or a built file's absolute path (which Please can give), made relative to
# it instead.
def relative [path: string]: nothing -> string {
    let path = ($path | str replace --all '\' '/')
    if (is-absolute $path) and ($path | str contains "/plz-out/") {
        $"plz-out/($path | split row '/plz-out/' | skip 1 | str join '/plz-out/')"
    } else {
        $path
    }
}

# Where a path from the config is.
def locate [root: string, path: string]: nothing -> string {
    let path = (relative $path)
    if (is-absolute $path) { $path } else { $root | path join $path }
}

# Where a path relative to the repository root is staged: a built output's
# path under plz-out/<gen|bin>/ is its path relative to the root.
def staged [path: string]: nothing -> string {
    if ($path | str starts-with "plz-out/") {
        $path | split row "/" | skip 2 | str join "/"
    } else {
        $path
    }
}

# The top-level entry of the site `site` that a staged path is in, or null if
# it's outside the site.
def component [site: string, path: string]: nothing -> any {
    let rest = if $site == "" {
        $path
    } else if ($path | str starts-with $"($site)/") {
        $path | str substring ($site | str length | $in + 1)..
    } else {
        return null
    }
    $rest | split row "/" | first
}

# Copies `src` to `dest`, dereferencing symlinks - a directory file by file,
# since a recursive `cp` would keep any symlinks inside it.
def copy [src: string, dest: string] {
    if ($src | path expand | path type) == "dir" {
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
    } else {
        mkdir ($dest | path dirname)
        cp $src $dest
    }
}

# Makes `link` point to `target` - see the header.
def link [target: string, link: string] {
    if not (is-windows) {
        ^ln -s $target $link
    } else if ($target | path type) == "dir" {
        ^cmd /c mklink /J ($link | str replace --all "/" '\') ($target | str replace --all "/" '\') | ignore
    } else {
        copy $target $link
    }
}

def --wrapped main [root: string, mode: string, config_path: string, ...args] {
    let config = (open $config_path)
    let hugo = if ($config.hugo | describe | str starts-with "record") {
        locate $root $config.hugo.repo
    } else {
        $config.hugo
    }
    let site = $config.site
    let entries = (
        ($config.srcs | each {|path| {source: true, path: $path} })
        ++ ($config.gen | each {|paths| $paths | split row " " | where $it != "" } | flatten | each {|path|
            {source: false, path: (relative $path)}
        })
    )

    # A stable directory per repository and target, replaced on every run.
    let key = ($"($root)//($config.label)" | hash md5 | str substring 0..<12)
    let tmp = if (is-windows) { $env.TEMP } else { $env.TMPDIR? | default "/tmp" }
    let stage = ($tmp | path join $"plz-hugo-preview-($key)")
    rm --recursive --force $stage
    mkdir ($stage | path join $site)

    let generated = ($entries | where not source | each {|e| component $site (staged $e.path) } | compact | uniq)
    for entry in $entries {
        let dest = (staged $entry.path)
        let c = (component $site $dest)
        if $entry.source and $c != null and $c not-in $generated {
            let target = ($stage | path join $site $c)
            if not ($target | path exists --no-symlink) {
                link ($root | path join $site $c) $target
            }
        } else {
            copy ($root | path join $entry.path) ($stage | path join $dest)
        }
    }

    # Before the arguments, so one of the user's own can override it.
    exec $hugo --source ($stage | path join $site) ...$args
}
