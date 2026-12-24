#!/usr/bin/env bash
set -euo pipefail

cd /root/safarride

echo "=== 1. Git & Sync Check ==="
git status --short
git log -n 3 --oneline

echo "=== 2. Keystore & build.gradle.kts Audit ==="
test -f /root/safarride-release.jks && echo "KEYSTORE: OK (/root/safarride-release.jks)" || echo "KEYSTORE: MISSING"
grep -nE "import java\.io\.FileInputStream|import java\.util\.Properties|props\.load\(stream\)" android/app/build.gradle.kts

echo "=== 3. Dependency Check ==="
grep -n "flutter_secure_storage" pubspec.yaml pubspec.lock | head -n 6

echo "=== 4. Optional Empty Record Commit (pass --record-commit to push) ==="
if [[ "${1:-}" == "--record-commit" ]]; then
  git commit --allow-empty -m "chore(android): record verified Properties and FileInputStream block in build.gradle.kts"
  git push origin main
fi

echo "=== 5. Next Manual Gates ==="
echo "- GitHub Actions: verify #14, #22, #66 (or latest run on 9c66191)"
echo "- Xperia 1 III QA: Google Sign-In conflict, biometric + restart, email reset, gated OTP"
echo "- Phase 2: lib/models/driver_onboarding_draft.dart"
