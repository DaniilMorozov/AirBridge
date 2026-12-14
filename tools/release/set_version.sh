#!/bin/bash
# One version for every system: tools/release/set_version.sh 3.5.0
set -euo pipefail
V=${1:?usage: set_version.sh 3.5.0}; [[ $V =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "a version is three numbers, like 3.5.0" >&2; exit 1; }
cd "$(dirname "$0")/../.."
IFS=. read -r A B C <<< "$V"; CODE=$((A * 10000 + B * 100 + C))
perl -pi -e "s/versionCode = \d+/versionCode = $CODE/; s/versionName = \"[^\"]+\"/versionName = \"$V\"/" android/app/build.gradle.kts
perl -pi -e "s/MARKETING_VERSION = [^;]+;/MARKETING_VERSION = $V;/" macOS/AirBridge.xcodeproj/project.pbxproj iOS/AirBridge.xcodeproj/project.pbxproj
perl -pi -e "s|<Version>[^<]+</Version>|<Version>$V</Version>|" windows/AirBridge/AirBridge.csproj
perl -0pi -e "s/(\[workspace\.package\]\nversion = \")[^\"]+/\${1}$V/" linux/Cargo.toml
# The lock file names the workspace's own crates with their version.
for c in app crypto features media net platform protocol session; do perl -0pi -e "s/(name = \"$c\"\nversion = \")[^\"]+(\"\n(?!source))/\${1}$V\${2}/" linux/Cargo.lock; done
"$(dirname "$0")/check_version.sh" "$V"
