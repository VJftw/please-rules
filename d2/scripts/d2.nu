# The d2 plugin's build actions and tests, run with the plugin's nu - reading
# Please's build (or test) variables from the environment:
#
#   d2.nu copy-file <path>         $SRCS/<path> (in an extracted archive) as $OUT
#   d2.nu render <format> <args>   renders $SRCS to $OUT with $TOOLS_D2 and args
#   d2.nu fmt-check                checks $DATA is formatted, with $TOOLS_D2

def main [] {
    error make {msg: "usage: d2.nu <copy-file|render|fmt-check> ..."}
}

def "main copy-file" [path: string] {
    cp ($env.SRCS | path join $path) $env.OUT
}

# D2 picks the output format from the output file's extension, so it renders
# to one named for `format`, which is then moved to $OUT - which can then be
# named anything.
def --wrapped "main render" [format: string, ...args] {
    let rendered = ($env.TMP_DIR | path join $"_rendered.($format)")
    ^$env.TOOLS_D2 ...$args $env.SRCS $rendered
    mv $rendered $env.OUT
}

def "main fmt-check" [] {
    ^$env.TOOLS_D2 fmt --check ...($env.DATA | split row " " | where $it != "")
}
