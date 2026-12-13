#!/usr/bin/env bash
# Build de Flutter web para Vercel (Root Directory = apps/mobile).
# Variables en Vercel: SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, WEB_APP_URL, SENTRY_DSN (opcional).
set -euo pipefail
FLUTTER_VERSION=3.50.2
[ -d "$HOME/flutter" ] || git clone -q --depth 1 -b "$FLUTTER_VERSION" https://github.com/flutter/flutter.git "$HOME/flutter"
export PATH="$HOME/flutter/bin:$PATH"
flutter config --no-analytics >/dev/null
flutter pub get
flutter gen-l10n
dart run build_runner build -d
flutter build web --release \
  --dart-define=FLAVOR=prod \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_PUBLISHABLE_KEY="$SUPABASE_PUBLISHABLE_KEY" \
  --dart-define=WEB_APP_URL="${WEB_APP_URL:-}" \
  --dart-define=SENTRY_DSN="${SENTRY_DSN:-}"
