# Nushell's checksum mirror (nushell/build_defs/versions.build_defs): the
# default hashes nushell_tool uses for a version it isn't given `hashes` for.
#
# Plain HTTPS-fetched from Nushell's own combined `SHA256SUMS` release asset
# (one file per version, covering every platform - not GPG-verified: Nushell
# doesn't publish a signature for it). See common.nu.

use scripts/mirrors/common.nu

# Matches nushell_tool's own triples - kept in sync by hand.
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

# The plugins that download a nu of their own, for their build actions - in
# <plugin>/third_party/nushell/BUILD.
const OWN_NU_PLUGINS = [d2 hugo k8s opa plantuml terraform]

# Updates the per-platform sha256s in a <plugin>/third_party/nushell/BUILD's
# `_PLATFORMS` (`"<platform>": ["<triple>", "<sha256>"]`) to `shas`.
def own-nu-hashes [content: string, shas: record]: nothing -> string {
    $content | lines | each {|line|
        let m = ($line | parse --regex '^(?<head>\s*"(?<platform>[a-z0-9_]+)": \["[^"]+", ")[0-9a-f]{64}(?<tail>"\],.*)$')
        if ($m | is-empty) { return $line }
        let digest = ($shas | get --optional $m.0.platform)
        if $digest == null { error make {msg: $"Nushell: no ($m.0.platform) checksum to write to a third_party/nushell/BUILD"} }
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
            # The nu each of those plugins downloads for itself, with its hashes.
            ...($OWN_NU_PLUGINS | each {|plugin| {
                file: [$plugin third_party nushell BUILD]
                pattern: '(\n_VERSION = ")([^"]+)(")'
                rewrite: {|content, shas| own-nu-hashes $content $shas }
            } })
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
