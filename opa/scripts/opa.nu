# The opa plugin's build actions and tests, run with the plugin's nu -
# reading Please's build (or test) variables from the environment:
#
#   opa.nu build <args>   bundles $SRCS (rooted at the first's directory) into
#                         $OUT, with $TOOLS_OPA and args
#   opa.nu eval <args>    evaluates $SRCS_SRCS (and $SRCS_INPUT, if set) with
#                         $TOOLS_OPA and args, writing the result to $OUT
#   opa.nu test <args>    tests $DATA, with $TOOLS_OPA and args

def main [] {
    error make {msg: "usage: opa.nu <build|eval|test> ..."}
}

def paths [var: string]: nothing -> list<string> {
    $env | get --optional $var | default "" | split row " " | where $it != ""
}

def --wrapped "main build" [...args] {
    let root = (paths SRCS | first | path dirname)
    ^$env.TOOLS_OPA build -b $root --follow-symlinks -o $env.OUT ...$args
}

def --wrapped "main eval" [...args] {
    let data = (paths SRCS_SRCS | each {|src| [-d $src] } | flatten)
    let input = (paths SRCS_INPUT | each {|src| [--input $src] } | flatten)
    ^$env.TOOLS_OPA eval ...$data ...$input ...$args o> $env.OUT
}

def --wrapped "main test" [...args] {
    ^$env.TOOLS_OPA test ...(paths DATA) ...$args
}
