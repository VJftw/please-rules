subinclude("///nushell//build_defs:nushell")

nu_binary(
    name = "registry",
    src = "registry.nu",
)

# The plugins' checksum mirrors - see mirror.nu.
nu_binary(
    name = "mirror",
    src = "mirror.nu",
    deps = ["//scripts/mirrors"],
)
