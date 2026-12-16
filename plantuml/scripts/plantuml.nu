# The plantuml plugin's build action, run with the plugin's nu - reading
# Please's build variables from the environment:
#
#   plantuml.nu render <format> <jvm args>
#
# renders $SRCS into $OUT, running PlantUML's jar ($TOOLS_JAR) with Java
# ($TOOLS_JAVA). Rendering via stdin/stdout means the output doesn't depend on
# the name PlantUML would otherwise pick (from the source's own name, or from
# `@startuml <name>`), while running from the source's own directory keeps
# `!include` resolution the same as rendering the file directly.

def main [] {
    error make {msg: "usage: plantuml.nu render <format> <jvm args>"}
}

def --wrapped "main render" [format: string, ...jvm_args] {
    let src = ($env.SRCS | path expand)
    let out = ($env.OUT | path expand)
    cd ($src | path dirname)
    open --raw $src
    | ^$env.TOOLS_JAVA ...$jvm_args -jar $env.TOOLS_JAR $"-t($format)" -charset UTF-8 -nbthread 1 -pipe
    | save --raw --force $out
}
