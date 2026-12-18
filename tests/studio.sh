#!/bin/bash
set -e
cd "$(dirname "$0")/.."
mkdir -p build/mc
export PAPER_COMPANION_HOME="$(mktemp -d)" PAPER_COMPANION_PREFS_SUITE=pc.test.$RANDOM
unset DEEPSEEK_API_KEY PAPER_COMPANION_BASE_URL
common="Sources/Models.swift Sources/ConversationMemory.swift Sources/Store.swift Sources/Shelf.swift"
run_test() {
 testname=$1
 shift
 swiftc -parse-as-library -module-cache-path build/mc "$@" "tests/$testname.swift" -o "build/$testname"
 "build/$testname"
}
if command -v node >/dev/null; then node tests/ResearchStudioTests.js; fi
run_test RichTranscriptTests
run_test StudioWebTests
run_test FigureTests Sources/PaperFigures.swift
run_test ShelfTests $common
run_test LiteratureTests $common Sources/Literature.swift Sources/ZoteroCatalog.swift
run_test ConversationMemoryTests $common Sources/ChatEngine.swift Sources/Evidence.swift Sources/Literature.swift
export DEEPSEEK_API_KEY=fixture
run_test StudioTests $common Sources/{ChatEngine,Evidence,Literature,DeepSeek,LocalInference,Settings,LLMProviders}.swift
run_test CompletionTests $common Sources/{ChatEngine,Evidence,Literature,DeepSeek,LocalInference,Settings,LLMProviders,TranslationService,SystemTranslator,RegionCapture}.swift
run_test DiscoveryTests $common Sources/{FolioTokens,NativeUI,Literature,LiteratureWindow,ZoteroCatalog}.swift
