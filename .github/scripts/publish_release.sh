#!/usr/bin/env bash
# Idempotent release publish: re-running never creates a duplicate release.
# Usage: publish_release.sh <tag> <dist-dir>
set -euo pipefail
TAG="$1"
DIST="$2"
NOTES="قافلة النيل $TAG — نموذج أول قابل للعب (6 عقد، 6 سلع، موسمان، 20 حدثاً).
أوفلاين كامل، عربي RTL. ملف arm64 لمعظم الهواتف الحديثة (منها realme C55).
تنبيه: توقيع تجريبي (debug) في هذه المرحلة؛ التثبيت فوق نسخة سابقة بتوقيع مختلف يتطلب حذف القديمة أولاً.
الأحجام وبصمات SHA-256 في SHA256SUMS.txt."
if gh release view "$TAG" >/dev/null 2>&1; then
  gh release upload "$TAG" "$DIST"/* --clobber
  gh release edit "$TAG" --notes "$NOTES"
else
  gh release create "$TAG" "$DIST"/* --title "قافلة النيل $TAG" --notes "$NOTES"
fi
