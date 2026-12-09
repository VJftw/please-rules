subinclude("///d2//build_defs:d2")

# classes depends on colors, demonstrating that a d2_library's own deps
# compose transitively - //:architecture_svg only lists ":classes" and never
# has to know colors.d2 exists.
d2_library(
    name = "colors",
    srcs = ["colors.d2"],
)

d2_library(
    name = "classes",
    srcs = ["classes.d2"],
    visibility = ["PUBLIC"],
    deps = [":colors"],
)
