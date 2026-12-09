# PlantUML's checksum mirror (plantuml/build_defs/versions.build_defs): the
# default hash the plantuml plugin uses for a `ToolVersion` without one of
# its own.
#
# Maven Central doesn't publish a `.sha256`/`.sha1`/`.asc` file for this
# artifact at all - so there's no checksum or signature to merely fetch: this
# downloads each version's actual jar and hashes it locally instead (so
# `--all` downloads every jar). Maven's version listing is a single small
# file, so it's always read whole. See common.nu.

use scripts/mirrors/common.nu

const MAVEN_BASE_URL = "https://repo1.maven.org/maven2/net/sourceforge/plantuml/plantuml"

export def mirror []: nothing -> record {
    {
        name: "PlantUML"
        file: [plantuml build_defs versions.build_defs]
        variable: PLANTUML_VERSIONS
        default: (common plzconfig-default plantuml tool_version)
        # Only PlantUML's current 1.x.y versioning - not its old single-number
        # versions (e.g. 8059), which would otherwise sort above them.
        newest: {|versions| common newest-version ($versions | where {|v| $v starts-with "1." }) }
        description: {|ctx| [
            "PlantUML jar checksums - Maven Central publishes none for this artifact,"
            "so each was computed by downloading and hashing the jar: the plantuml"
            "plugin's default hash for a `ToolVersion` without one of its own."
        ] }
        versions: {|ctx, known|
            # Maven lists versions oldest first.
            common fetch $"($MAVEN_BASE_URL)/maven-metadata.xml"
            | decode utf-8
            | parse --regex '<version>(?<version>[^<]+)</version>'
            | get version
            | reverse
        }
        checksums: {|ctx, version|
            try {
                common fetch $"($MAVEN_BASE_URL)/($version)/plantuml-($version).jar" | hash sha256
            } catch {
                print --stderr $"> No jar for PlantUML ($version), skipping"
                null
            }
        }
    }
}
