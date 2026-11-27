// swift-tools-version:5.9
//
// Builds the OpenAPS (oref) algorithm from Trio as a module Loop can link.
//
// The algorithm sources are NOT copied into this repository. Scripts/fetch_trio_algorithm.sh
// fetches them (with Trio's MIT license) from the Trio fork and commit in trio-source.txt
// into ./TrioSources before building. This mirrors Trio's own AlgorithmPackage, which
// builds the same files standalone.
//
// Facade/ holds the only code written for Loop: a small public API over the algorithm.

import PackageDescription

let trio = "TrioSources/Trio/Sources"

let models = [
    "Autosens", "BGTargets", "BasalProfileEntry", "BloodGlucose", "CarbRatios", "CarbsEntry",
    "Determination", "IOBEntry", "InsulinSensitivities", "Override", "Preferences", "PumpHistoryEvent",
    "PumpSettings", "TDD", "TempBasal", "TempTarget", "TrioCustomOrefVariables"
].map { "\(trio)/Models/\($0).swift" }

let helpers = [
    "ConvenienceExtensions", "Decimal+Extensions", "Formatters", "JSON", "Rounding",
    "String+Extensions", "TherapySettingsUtil", "TimeInterval+Convenience"
].map { "\(trio)/Helpers/\($0).swift" }

let package = Package(
    name: "OrefAlgorithm",
    defaultLocalization: "en",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "OrefAlgorithm", targets: ["OrefAlgorithm"])
    ],
    targets: [
        .target(
            name: "OrefAlgorithm",
            path: ".",
            exclude: ["README.md", "trio-source.txt"],
            sources: ["\(trio)/APS/OpenAPSSwift", "\(trio)/APS/Extensions/DecimalExtensions.swift"]
                + models + helpers + ["Facade"],
            swiftSettings: [.define("TRIO_ALGORITHM_PACKAGE")]
        )
    ]
)
