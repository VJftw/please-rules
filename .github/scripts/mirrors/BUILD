subinclude("///nushell//build_defs:nushell")

# The checksum mirrors' shared driver (common.nu) and each tool's
# implementation - run by //scripts:mirror.
nu_library(
    name = "mirrors",
    srcs = glob(["*.nu"]),
    visibility = ["//scripts:all"],
)
