#!/bin/zsh
# Compila una vez y ejecuta cada grupo de tests en paralelo.
set -eu
cd "${0:A:h}/.."
xcodegen generate -q
log=$(mktemp)
xcodebuild build-for-testing -project Brisa.xcodeproj -scheme Brisa -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath build/tests >$log 2>&1 || { grep -E 'error:' $log | sort -u; exit 1; }
grep -E 'warning:' $log | grep -v appintents | sort -u || true
bundle=build/tests/Build/Products/Debug/BrisaTests.xctest
pids=()
for suite in SafetyTests ScannerTests SystemTests OrganizerTests OrganizerStoreTests DevFoldersTests DryRunTests OrphansTests UtilitiesTests WindowSwitchTests NotesTests InterfaceTests TrackpadZoneTests UpdateTests LanguageTests ShelfTests ClipsTests; do
  xcrun xctest -XCTest $suite $bundle >$log.$suite 2>&1 & pids+=($!)
done
failed=0
for pid in $pids; do wait $pid || failed=1; done
grep -hE 'error:|Executed' $log.*Tests | sort -u
exit $failed
