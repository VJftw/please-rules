# The default value of the plugin's `Nushell` config: the nu its build actions
# and runners (scripts/*.nu) run with - downloaded here, rather than needing
# the nushell plugin too.
_VERSION = "0.117.0"

_PLATFORMS = {
    "linux_amd64": ["x86_64-unknown-linux-musl", "2b808786d44af41170a29f8b9a15b5113bb6ea5dda9221098eca932f8a149924"],
    "linux_arm64": ["aarch64-unknown-linux-musl", "19966b94ae19f52e2cf0402cb99844ddfa06e2361cf6c77b1b2e29abd17e9188"],
    "darwin_amd64": ["x86_64-apple-darwin", "f44a99227d1fd19d7da9b4a60adbe32bf45700dc25f1a3cb08e4979dee0c1b2f"],
    "darwin_arm64": ["aarch64-apple-darwin", "1d0e642ef3bff22113a82749a0fa24a0126f4fea0db46a5909e56e94a4b57527"],
}

_platform = f"{CONFIG.OS}_{CONFIG.ARCH}"

if _platform in _PLATFORMS:
    _triple = _PLATFORMS[_platform][0]
    _sha256 = _PLATFORMS[_platform][1]

    remote_file(
        name = "nu",
        url = f"https://github.com/nushell/nushell/releases/download/{_VERSION}/nu-{_VERSION}-{_triple}.tar.gz",
        hashes = [f"sha256: {_sha256}"],
        extract = True,
        strip_prefix = f"nu-{_VERSION}-{_triple}",
        binary = True,
        entry_points = {"nu": "nu"},
        visibility = ["PUBLIC"],
    )
