# The hugo plugin's build actions, run with the plugin's nu - reading Please's
# build variables from the environment:
#
#   hugo.nu copy-file <path>     $SRCS/<path> (in an extracted archive) as $OUT
#   hugo.nu unpack-pkg           the hugo binary in $SRCS (a macOS .pkg
#                                installer) as $OUT - with macOS's own pkgutil
#   hugo.nu build <dir> <args>   renders the site in <dir> into $OUT, with
#                                $TOOLS_HUGO and args

def main [] {
    error make {msg: "usage: hugo.nu <copy-file|unpack-pkg|build> ..."}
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

def "main unpack-pkg" [] {
    let expanded = ($env.TMP_DIR | path join expanded)
    # By its full path: /usr/sbin isn't on the PATH Please builds with.
    ^/usr/sbin/pkgutil --expand-full $env.SRCS $expanded
    let hugo = (glob --no-dir ($expanded | path join "**" "hugo") | first)
    cp $hugo $env.OUT
}

def --wrapped "main build" [dir: string, ...args] {
    # Real copies, not whatever Please staged the sources as - Hugo's
    # content/layout walkers silently skip symlinked files. A directory
    # (e.g. another rule's directory output) is copied with its whole
    # contents, at the same path.
    let site = ($env.TMP_DIR | path join _site)
    for src in (paths SRCS) {
        let dest = ($site | path join $src)
        if ($src | path expand | path type) == "dir" {
            copy-contents $src $dest
        } else {
            mkdir ($dest | path dirname)
            cp $src $dest
        }
    }
    mkdir $env.OUT
    ^$env.TOOLS_HUGO --source ($site | path join $dir) --destination ($env.OUT | path expand) --noBuildLock ...$args
}
