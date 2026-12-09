subinclude("///plantuml//build_defs:plantuml", "///d2//build_defs:d2")

# Every diagram - PlantUML and D2 alike - rendered into this package. hugo.toml
# mounts it at /diagrams/ in the site.
filegroup(
    name = "diagrams",
    srcs = [
        plantuml_diagram(
            name = splitext(src)[0],
            src = src,
        )
        for src in glob(["*.puml"])
    ] + [
        d2_diagram(
            name = splitext(src)[0],
            src = src,
        )
        for src in glob(["*.d2"])
    ],
    visibility = ["//slides:all"],
)
