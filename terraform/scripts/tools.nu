# The terraform plugin's toolchain and provider build actions - each laying
# out its input, $SRCS (a file, or a directory - e.g. an extracted archive),
# in its output, $OUT:
#
#   tools.nu copy-file <path>   $SRCS/<path> as $OUT
#   tools.nu copy-dir <path>    $SRCS's contents into $OUT/<path>
#   tools.nu place-file <path>  $SRCS as $OUT/<path>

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

def main [] {
    error make {msg: "usage: tools.nu <copy-file|copy-dir|place-file> <path>"}
}

def "main copy-file" [path: string] {
    mkdir ($env.OUT | path dirname)
    cp ($env.SRCS | path join $path) $env.OUT
}

def "main copy-dir" [path: string] {
    copy-contents $env.SRCS ($env.OUT | path join $path)
}

def "main place-file" [path: string] {
    let dest = ($env.OUT | path join $path)
    mkdir ($dest | path dirname)
    cp $env.SRCS $dest
}
