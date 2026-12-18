#!/bin/bash
# Sign the universal disk image and feed using Google Cloud Secret Manager.
set +x
set -euo pipefail
cd "$(dirname "$0")/.."
sdk=$(packaging/sparkle.sh)
version=$(cat VERSION)
dir=${1:?Expected release directory}
archive=Scribe-Bar-Universal.dmg
minimum=12.0
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
project=$(git config --local --get scribebar.signingProject) || {
  echo "Configure scribebar.signingProject in this checkout first." >&2; exit 1
}
# Read once. Keep the seed out of files, environment variables and process arguments.
unset signing_key
signing_key=$(gcloud secrets versions access 1 --project="$project" --secret=scribe-bar-sparkle-private-key --quiet)
trap 'unset signing_key' EXIT
printf '%s\n' "$signing_key" | swift packaging/check-signing-key.swift
sign() {
  printf '%s\n' "$signing_key" | "$sdk/bin/sign_update" --ed-key-file - "$@"
}
signature=$(sign -p "$dir/$archive")
sign --verify "$dir/$archive" "$signature"
url="https://github.com/andlukass/scribe-bar/releases/download/v$version/$archive"
feed="$dir/appcast.xml"
cat > "$feed" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Scribe Bar</title>
    <sparkle:bundleIdentifier>local.scribebar.mac</sparkle:bundleIdentifier>
    <item>
      <title>Scribe Bar $version</title>
      <sparkle:version>$version</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$minimum</sparkle:minimumSystemVersion>
      <enclosure url="$url" length="$(stat -f %z "$dir/$archive")" type="application/octet-stream" sparkle:edSignature="$signature"/>
XML
shopt -s nullglob
patches=("$dir"/Scribe-Bar-*-"$version".delta)
if (( ${#patches[@]} )); then
  echo '      <sparkle:deltas>' >> "$feed"
  for patch in "${patches[@]}"; do
    name=${patch##*/}
    from=${name#Scribe-Bar-}
    from=${from%-$version.delta}
    [[ $from =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
    signature=$(sign -p "$patch")
    sign --verify "$patch" "$signature"
    cat >> "$feed" <<XML
        <enclosure url="${url%/*}/$name" length="$(stat -f %z "$patch")" type="application/octet-stream" sparkle:deltaFrom="$from" sparkle:edSignature="$signature"/>
XML
  done
  echo '      </sparkle:deltas>' >> "$feed"
fi
cat >> "$feed" <<XML
    </item>
  </channel>
</rss>
XML
sign "$feed"
sign --verify "$feed"
