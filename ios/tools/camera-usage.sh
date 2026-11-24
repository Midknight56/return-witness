#!/bin/sh
# The system permission prompt takes its words from the shared table bundled in the app.
set -eu
info="${TARGET_BUILD_DIR:?}/${INFOPLIST_PATH:?}"
table="$SRCROOT/../shared/tables/strings.domain.en.json"
usage=$(/usr/bin/ruby -rjson -e 'words = JSON.parse(File.read(ARGV.fetch(0))); puts [words.fetch("capture.out_title"), words.fetch("capture.back_title")].join(" / ")' "$table")
pb=/usr/libexec/PlistBuddy
"$pb" -c "Delete :NSCameraUsageDescription" "$info" 2>/dev/null || true
"$pb" -c "Add :NSCameraUsageDescription string $usage" "$info"
