#!/bin/zsh
set -euo pipefail

VERSION="${1:-v1.0.0}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
DIST_DIR="$PROJECT_DIR/dist"
APP_BUNDLE="$DIST_DIR/ClearLens.app"
ARCH="$(uname -m)"
ARCHIVE_NAME="ClearLens-${VERSION}-macOS-${ARCH}.zip"
ARCHIVE_PATH="$DIST_DIR/$ARCHIVE_NAME"
CHECKSUM_PATH="$DIST_DIR/SHA256SUMS.txt"

"$SCRIPT_DIR/bundle_app.sh" "$VERSION"

echo "🗜️  Creating release archive: $ARCHIVE_NAME"
rm -f "$ARCHIVE_PATH" "$CHECKSUM_PATH"
ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ARCHIVE_PATH"

echo "🔐 Generating SHA-256 checksum..."
(cd "$DIST_DIR" && shasum -a 256 "$ARCHIVE_NAME" > "$(basename "$CHECKSUM_PATH")")

cat "$CHECKSUM_PATH"
echo "✅ Release artifacts ready in $DIST_DIR"
