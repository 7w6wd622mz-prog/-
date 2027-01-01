#!/usr/bin/env bash
# Linux 沙箱内的逻辑层回归检查（不能替代 macOS/Xcode 构建，只覆盖纯 Swift 逻辑与数据库）
set -euo pipefail
cd "$(dirname "$0")/../.."
SWIFTC="${SWIFTC:-swiftc}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/module.modulemap" <<'MM'
module SQLite3 [system] {
    header "/usr/include/sqlite3.h"
    link "sqlite3"
    export *
}
MM

# AIClient.swift 在 iOS 只需 Foundation，Linux 需要 FoundationNetworking
{ echo "import Foundation"; echo "import FoundationNetworking"; cat YinyuAccount/Integrations/AI/AIClient.swift; } > "$TMP/AIClient.swift"

"$SWIFTC" -parse $(find YinyuAccount -name "*.swift" | sort)
echo "PARSE_OK"

"$SWIFTC" -typecheck -I "$TMP" \
  YinyuAccount/Core/Models/Models.swift YinyuAccount/Core/Models/GrowthModels.swift YinyuAccount/Core/Models/ComparisonModels.swift scripts/linux-check/Stubs.swift scripts/linux-check/OCRShim.swift scripts/linux-check/URLSessionShim.swift \
  YinyuAccount/Core/Database/Migrations.swift YinyuAccount/Core/Database/SQLiteDatabase.swift YinyuAccount/Core/Database/Repositories.swift \
  YinyuAccount/Core/Services/Dedupe.swift YinyuAccount/Core/Services/StatsService.swift YinyuAccount/Core/Services/KnowledgeService.swift \
  YinyuAccount/Core/Services/GrowthService.swift YinyuAccount/Core/Services/ComparisonService.swift YinyuAccount/Core/Services/AnalysisService.swift YinyuAccount/Core/Services/PredictionService.swift YinyuAccount/Core/Services/CopyFeatureAnalyzer.swift YinyuAccount/Core/Services/CopyLibraryService.swift YinyuAccount/Core/Services/StudioService.swift \
  YinyuAccount/Core/Services/BackupService.swift YinyuAccount/Core/Services/MetricSnapshotMerge.swift YinyuAccount/Core/Services/LegalContent.swift YinyuAccount/Core/Services/SplashPlan.swift YinyuAccount/Core/Services/ScreenshotCalibration.swift YinyuAccount/Core/Services/ScreenshotImporter.swift YinyuAccount/Core/Services/ScreenshotParser.swift YinyuAccount/Core/Services/ScreenshotBatchMerger.swift YinyuAccount/Core/Services/FanInsightStore.swift \
  "$TMP/AIClient.swift" YinyuAccount/Integrations/AI/PromptTemplates.swift
echo "TYPECHECK_OK"

"$SWIFTC" -O -parse-as-library -I "$TMP" \
  YinyuAccount/Core/Models/Models.swift YinyuAccount/Core/Models/GrowthModels.swift YinyuAccount/Core/Models/ComparisonModels.swift scripts/linux-check/Stubs.swift scripts/linux-check/OCRShim.swift scripts/linux-check/URLSessionShim.swift \
  YinyuAccount/Core/Database/Migrations.swift YinyuAccount/Core/Database/SQLiteDatabase.swift YinyuAccount/Core/Database/Repositories.swift \
  YinyuAccount/Core/Services/Dedupe.swift YinyuAccount/Core/Services/StatsService.swift YinyuAccount/Core/Services/KnowledgeService.swift \
  YinyuAccount/Core/Services/GrowthService.swift YinyuAccount/Core/Services/ComparisonService.swift YinyuAccount/Core/Services/AnalysisService.swift YinyuAccount/Core/Services/PredictionService.swift YinyuAccount/Core/Services/CopyFeatureAnalyzer.swift YinyuAccount/Core/Services/CopyLibraryService.swift YinyuAccount/Core/Services/StudioService.swift \
  YinyuAccount/Core/Services/BackupService.swift YinyuAccount/Core/Services/MetricSnapshotMerge.swift YinyuAccount/Core/Services/LegalContent.swift YinyuAccount/Core/Services/SplashPlan.swift YinyuAccount/Core/Services/ScreenshotCalibration.swift YinyuAccount/Core/Services/ScreenshotImporter.swift YinyuAccount/Core/Services/ScreenshotParser.swift YinyuAccount/Core/Services/ScreenshotBatchMerger.swift YinyuAccount/Core/Services/FanInsightStore.swift \
  "$TMP/AIClient.swift" YinyuAccount/Integrations/AI/PromptTemplates.swift \
  scripts/linux-check/TestMain.swift -o "$TMP/runlogic"
"$TMP/runlogic"
