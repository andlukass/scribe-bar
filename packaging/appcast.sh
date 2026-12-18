#!/bin/bash
# Sign the universal disk image and feed using the release Mac's Keychain.
set -euo pipefail
cd "$(dirname "$0")/.."
sdk=$(packaging/sparkle.sh)
account=local.scribebar.mac
version=$(cat VERSION)
dir=${1:?Expected release directory}
archive=Scribe-Bar-Universal.dmg
minimum=12.0
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
[[ "$("$sdk/bin/generate_keys" --account "$account" -p)" == "$(cat packaging/sparkle.pub)" ]] || {
  echo "This Mac does not have the Scribe Bar release key." >&2; exit 1
}
sign=("$sdk/bin/sign_update" --account "$account")
signature=$("${sign[@]}" -p "$dir/$archive")
"${sign[@]}" --verify "$dir/$archive" "$signature"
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
    </item>
  </channel>
</rss>
XML
"${sign[@]}" "$feed"
"${sign[@]}" --verify "$feed"
