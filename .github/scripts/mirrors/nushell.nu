# Nushell's checksum mirror (nushell/build_defs/versions.build_defs): the
# default hashes nushell_tool uses for a version it isn't given `hashes` for.
#
# Plain HTTPS-fetched from Nushell's own combined `SHA256SUMS` release asset
# (one file per version, covering every platform - not GPG-verified: Nushell
# doesn't publish a signature for it). See common.nu.

use scripts/mirrors/common.nu

# Matches nushell_tool's own triples (plus Windows, which Please doesn't run
# on, for completeness) - kept in sync by hand.
const TRIPLES = {
    linux_amd64: "x86_64-unknown-linux-musl"
    linux_arm64: "aarch64-unknown-linux-musl"
    darwin_amd64: "x86_64-apple-darwin"
    darwin_arm64: "aarch64-apple-darwin"
    windows_amd64: "x86_64-pc-windows-msvc"
    windows_arm64: "aarch64-pc-windows-msvc"
}

def asset-name [version: string, platform: string]: nothing -> string {
    let ext = if ($platform | str starts-with "windows_") { "zip" } else { "tar.gz" }
    $"nu-($version)-($TRIPLES | get $platform).($ext)"
}

def checksums [version: string]: nothing -> any {
    let url = $"https://github.com/nushell/nushell/releases/download/($version)/SHA256SUMS"
    let content = (try { common fetch $url | decode utf-8 } catch { null })
    if $content == null {
        print --stderr $"> No SHA256SUMS for nushell ($version), skipping"
        return null
    }
    let sums = ($content
        | lines
        | parse --regex '^(?<digest>[0-9a-f]{64})\s+\*?(?<name>\S+)$'
        | reduce --fold {} {|row, acc| $acc | insert $row.name $row.digest })
    $TRIPLES | columns | reduce --fold {} {|platform, shas|
        let digest = ($sums | get --optional (asset-name $version $platform))
        if $digest == null { $shas } else { $shas | insert $platform $digest }
    }
}

# Updates the per-platform sha256s in terraform/third_party/nushell/BUILD's
# `_PLATFORMS` (`"<platform>": ["<triple>", "<sha256>"]`) to `shas`.
def terraform-hashes [content: string, shas: record]: nothing -> string {
    $content | lines | each {|line|
        let m = ($line | parse --regex '^(?<head>\s*"(?<platform>[a-z0-9_]+)": \["[^"]+", ")[0-9a-f]{64}(?<tail>"\],.*)$')
        if ($m | is-empty) { return $line }
        let digest = ($shas | get --optional $m.0.platform)
        if $digest == null { error make {msg: $"Nushell: no ($m.0.platform) checksum to write to terraform/third_party/nushell/BUILD"} }
        $m.0.head + $digest + $m.0.tail
    } | str join "\n" | $in + "\n"
}

export def mirror []: nothing -> record {
    {
        name: "Nushell"
        file: [nushell build_defs versions.build_defs]
        variable: NUSHELL_VERSIONS
        pins: [
            (common plzconfig-default nushell tool_version)
            # The nu the terraform plugin downloads for itself, with its hashes.
            {
                file: [terraform third_party nushell BUILD]
                pattern: '(\n_VERSION = ")([^"]+)(")'
                rewrite: {|content, shas| terraform-hashes $content $shas }
            }
        ]
        description: {|ctx| [
            "Nushell release checksums, from Nushell's own GitHub release SHA256SUMS"
            "files: nushell_tool's default hashes for a version it isn't given"
            "`hashes` for."
        ] }
        versions: {|ctx, known|
            common list-new-github-versions nushell/nushell $known {|releases|
                $releases
                | where {|r| not $r.prerelease and not $r.draft and ($r.tag_name =~ '^[0-9]+\.[0-9]+\.[0-9]+$') }
                | get tag_name
            }
        }
        checksums: {|ctx, version| checksums $version }
    }
}
