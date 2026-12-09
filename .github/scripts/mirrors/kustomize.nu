# kustomize's checksum mirror (k8s/build_defs/kustomize_versions.build_defs):
# the default hashes kustomize_tool uses for a version it isn't given
# `hashes` for.
#
# Plain HTTPS-fetched from kustomize's own release `checksums.txt` - not
# GPG-verified, as kustomize doesn't publish a signature for it. Bounded to
# the 5.x line - extend `MAJOR` below once kustomize ships a 6.x. See
# common.nu.

use scripts/mirrors/common.nu

const MAJOR = "5"

def checksums [version: string]: nothing -> any {
    let url = $"https://github.com/kubernetes-sigs/kustomize/releases/download/kustomize/v($version)/checksums.txt"
    let content = (try { common fetch $url | decode utf-8 } catch { null })
    if $content == null {
        print --stderr $"> No checksums.txt for ($version), skipping"
        return null
    }
    $content
    | lines
    | where {|line| ($line | str trim) != "" }
    | parse --regex '^(?<sha256>\S+)\s+kustomize_v[0-9.]+_(?<platform>.+)\.(?:tar\.gz|zip)\s*$'
    | reduce --fold {} {|row, acc| $acc | upsert $row.platform $row.sha256 }
}

export def mirror []: nothing -> record {
    {
        name: "kustomize"
        file: [k8s build_defs kustomize_versions.build_defs]
        variable: KUSTOMIZE_VERSIONS
        default: (common plzconfig-default k8s kustomize_version)
        description: {|ctx| [
            $"kustomize ($MAJOR).x release checksums, from kustomize's own release checksums.txt:"
            "kustomize_tool's default hashes for a version it isn't given `hashes` for."
        ] }
        versions: {|ctx, known|
            common list-new-github-versions kubernetes-sigs/kustomize $known {|releases|
                $releases
                | get tag_name
                | parse --regex ('^kustomize/v(?<version>' + $MAJOR + '\.[0-9]+\.[0-9]+)$')
                | get version
            }
        }
        checksums: {|ctx, version| checksums $version }
    }
}
