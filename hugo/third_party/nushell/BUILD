# The default value of the plugin's `Nushell` config: the nu its build actions
# and runners (scripts/*.nu) run with - downloaded here, rather than needing
# the nushell plugin too. Kept at the newest Nushell release, with its
# hashes, by .github/scripts/mirrors/nushell.nu.
_VERSION = "0.118.0"

_PLATFORMS = {
    "linux_amd64": ["x86_64-unknown-linux-musl", "e092c5e6ce99401850b12cc7e8e7ff642c5f976db13130e2a2add7e4f2b87b56"],
    "linux_arm64": ["aarch64-unknown-linux-musl", "0d3c1a8db25e21b922c48a6b7837b9ed09e4e12fe1b215942f8145605de1e6ec"],
    "darwin_amd64": ["x86_64-apple-darwin", "452089261daf2f75bdba437c99c90d335ef93030ba3805decc0ebf7109964a05"],
    "darwin_arm64": ["aarch64-apple-darwin", "c5068c9eb4f4d78504ac8acf5899655964db42ee6aa443256970bf02e89a046c"],
    "windows_amd64": ["x86_64-pc-windows-msvc", "6ba22579b3c2c9a4a7754b195f83469b2dc2106642f5cc9d880d26300a8978b0"],
    "windows_arm64": ["aarch64-pc-windows-msvc", "e4ff8333acfd6341b58c3e3163f59af75a9b30a4d189dd5cf97a3ccafd90329e"],
}

_platform = f"{CONFIG.OS}_{CONFIG.ARCH}"

if _platform in _PLATFORMS:
    _triple = _PLATFORMS[_platform][0]
    _sha256 = _PLATFORMS[_platform][1]
    _windows = CONFIG.OS == "windows"

    remote_file(
        name = "nu",
        url = f"https://github.com/nushell/nushell/releases/download/{_VERSION}/nu-{_VERSION}-{_triple}." + ("zip" if _windows else "tar.gz"),
        hashes = [f"sha256: {_sha256}"],
        extract = True,
        # Nushell's Windows archives have no top-level directory.
        strip_prefix = "" if _windows else f"nu-{_VERSION}-{_triple}",
        binary = True,
        entry_points = {"nu": "nu.exe" if _windows else "nu"},
        visibility = ["PUBLIC"],
    )
