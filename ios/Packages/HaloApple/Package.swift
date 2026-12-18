// swift-tools-version: 6.2
import PackageDescription

// HaloApple: Apple-platform layers and feature modules of Halo.
// Boundaries remain compiler-enforced via target dependencies: only HaloMatrixAdapter depends on
// MatrixRustSDK, and no Feature* target depends on infrastructure or another Feature*.
let package = Package(
    name: "HaloApple",
    defaultLocalization: "en",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "HaloPersistence", targets: ["HaloPersistence"]),
        .library(name: "HaloPlatform", targets: ["HaloPlatform"]),
        .library(name: "HaloMatrixAdapter", targets: ["HaloMatrixAdapter"]),
        .library(name: "HaloDesignSystem", targets: ["HaloDesignSystem"]),
        .library(name: "HaloBotRendering", targets: ["HaloBotRendering"]),
        .library(name: "HaloLifeRendering", targets: ["HaloLifeRendering"]),
        .library(name: "HaloCardRendering", targets: ["HaloCardRendering"]),
        .library(name: "HaloBadgeRendering", targets: ["HaloBadgeRendering"]),
        .library(name: "FeatureOnboarding", targets: ["FeatureOnboarding"]),
        .library(name: "FeatureRoomList", targets: ["FeatureRoomList"]),
        .library(name: "FeatureTimeline", targets: ["FeatureTimeline"]),
        .library(name: "FeatureMedia", targets: ["FeatureMedia"]),
        .library(name: "FeatureRoomDetails", targets: ["FeatureRoomDetails"]),
        .library(name: "FeatureProfile", targets: ["FeatureProfile"]),
        .library(name: "FeatureSearch", targets: ["FeatureSearch"]),
        .library(name: "FeatureStickers", targets: ["FeatureStickers"]),
        .library(name: "FeatureBotActivity", targets: ["FeatureBotActivity"]),
        .library(name: "FeatureSettings", targets: ["FeatureSettings"]),
        .library(name: "FeatureLifeShare", targets: ["FeatureLifeShare"]),
        .library(name: "FeatureCards", targets: ["FeatureCards"]),
        .library(name: "FeatureCoin", targets: ["FeatureCoin"]),
        .library(name: "FeatureHaloBadges", targets: ["FeatureHaloBadges"]),
    ],
    dependencies: [
        .package(path: "../HaloCore"),
        // The effects engine (halo-emoji), from a sibling checkout while its per-send seed work (ADR-0031) is unreleased.
        // Switch back to a pinned release (`.package(url: "https://github.com/evan1ee/halo-emoji.git", exact: "<x.y.z>")`)
        // in its own change once halo-emoji tags it (halo-emoji RELEASE_PROCESS).
        .package(path: "../../../../halo-emoji"),
        .package(url: "https://github.com/groue/GRDB.swift", exact: "7.12.0"),
        .package(url: "git@github.com:evan1ee/matrix-rust-components-swift.git", exact: "26.11.17-halo.2"),  // Halo build (ADR-0027); private, cloned with your own git access
    ],
    targets: [
        // Infrastructure layers
        .target(
            name: "HaloPersistence",
            dependencies: [
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
                .product(name: "GRDB", package: "GRDB.swift"),
            ]
        ),
        .testTarget(
            name: "HaloPersistenceTests",
            dependencies: [
                "HaloPersistence",
                .product(name: "HaloApplication", package: "HaloCore"),
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
                .product(name: "HaloTestSupport", package: "HaloCore"),
            ]
        ),

        .target(
            name: "HaloPlatform",
            dependencies: [
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
            ],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "HaloPlatformTests",
            dependencies: [
                "HaloPlatform",
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
                .product(name: "HaloTestSupport", package: "HaloCore"),
            ]
        ),

        .target(
            name: "HaloMatrixAdapter",
            dependencies: [
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
                .product(name: "MatrixRustSDK", package: "matrix-rust-components-swift"),
            ],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "HaloMatrixAdapterTests",
            dependencies: [
                "HaloMatrixAdapter",
                "HaloPersistence",
                .product(name: "HaloApplication", package: "HaloCore"),
                .product(name: "HaloTestSupport", package: "HaloCore"),
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
            ]
        ),

        // Presentation shared layers
        .target(
            name: "HaloDesignSystem",
            dependencies: [
                .product(name: "HaloFoundation", package: "HaloCore"),
                .product(name: "HaloFX", package: "halo-emoji"),
            ],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "HaloDesignSystemTests",
            dependencies: ["HaloDesignSystem", .product(name: "HaloFoundation", package: "HaloCore")]
        ),

        .target(
            name: "HaloBotRendering",
            dependencies: [
                "HaloDesignSystem",
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
            ],
            resources: [.process("Resources")]
        ),
        .testTarget(name: "HaloBotRenderingTests", dependencies: ["HaloBotRendering"]),

        // LifeShare cards (ADR-0029): shown in the timeline and in LifeShare's previews; no business logic.
        .target(
            name: "HaloLifeRendering",
            dependencies: [
                "HaloDesignSystem",
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
            ],
            resources: [.process("Resources")]
        ),
        .testTarget(name: "HaloLifeRenderingTests", dependencies: ["HaloLifeRendering", .product(name: "HaloDomain", package: "HaloCore")]),

        // Halo Cards (ADR-0030): the card face, artworks, step chip and action buttons, shown in the timeline and in the
        // Card Collection; no business logic.
        .target(
            name: "HaloCardRendering",
            dependencies: [
                "HaloDesignSystem",
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
            ],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "HaloCardRenderingTests",
            dependencies: [
                "HaloCardRendering",
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
                .product(name: "HaloTestSupport", package: "HaloCore"),
            ]
        ),

        // Halo Badge (ADR-0033): the medal, its materials and built-in templates; no business logic.
        .target(
            name: "HaloBadgeRendering",
            dependencies: [
                "HaloDesignSystem",
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
            ],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "HaloBadgeRenderingTests",
            dependencies: [
                "HaloBadgeRendering",
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
            ]
        ),

        // Features
        .target(
            name: "FeatureOnboarding",
            dependencies: [
                "HaloDesignSystem",
                .product(name: "HaloApplication", package: "HaloCore"),
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
            ],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "FeatureOnboardingTests",
            dependencies: [
                "FeatureOnboarding",
                .product(name: "HaloTestSupport", package: "HaloCore"),
            ]
        ),

        .target(
            name: "FeatureRoomList",
            dependencies: [
                "HaloDesignSystem",
                .product(name: "HaloApplication", package: "HaloCore"),
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
            ],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "FeatureRoomListTests",
            dependencies: [
                "FeatureRoomList",
                .product(name: "HaloTestSupport", package: "HaloCore"),
            ]
        ),

        .target(
            name: "FeatureTimeline",
            dependencies: [
                "HaloBotRendering",
                "HaloLifeRendering",
                "HaloCardRendering",
                "HaloDesignSystem",
                .product(name: "HaloFX", package: "halo-emoji"),
                // Every effect Halo has ever sent still plays: the release library plus Halo FX's archive (0.2.0 split them).
                .product(name: "HaloFXArchive", package: "halo-emoji"),
                .product(name: "HaloApplication", package: "HaloCore"),
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
            ],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "FeatureTimelineTests",
            dependencies: [
                "FeatureTimeline",
                .product(name: "HaloFX", package: "halo-emoji"),
                .product(name: "HaloFXArchive", package: "halo-emoji"),
                .product(name: "HaloTestSupport", package: "HaloCore"),
            ]
        ),

        .target(
            name: "FeatureMedia",
            dependencies: [
                "HaloDesignSystem",
                .product(name: "HaloApplication", package: "HaloCore"),
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
            ],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "FeatureMediaTests",
            dependencies: [
                "FeatureMedia",
                .product(name: "HaloTestSupport", package: "HaloCore"),
            ]
        ),

        .target(
            name: "FeatureRoomDetails",
            dependencies: [
                "HaloDesignSystem",
                .product(name: "HaloApplication", package: "HaloCore"),
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
            ],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "FeatureRoomDetailsTests",
            dependencies: [
                "FeatureRoomDetails",
                .product(name: "HaloTestSupport", package: "HaloCore"),
            ]
        ),

        .target(
            name: "FeatureProfile",
            dependencies: [
                "HaloDesignSystem",
                .product(name: "HaloApplication", package: "HaloCore"),
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
            ],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "FeatureProfileTests",
            dependencies: [
                "FeatureProfile",
                .product(name: "HaloTestSupport", package: "HaloCore"),
            ]
        ),

        .target(
            name: "FeatureSearch",
            dependencies: [
                "HaloDesignSystem",
                .product(name: "HaloApplication", package: "HaloCore"),
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
            ],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "FeatureSearchTests",
            dependencies: [
                "FeatureSearch",
                .product(name: "HaloTestSupport", package: "HaloCore"),
            ]
        ),

        .target(
            name: "FeatureStickers",
            dependencies: [
                "HaloDesignSystem",
                .product(name: "HaloApplication", package: "HaloCore"),
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
            ],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "FeatureStickersTests",
            dependencies: [
                "FeatureStickers",
                .product(name: "HaloTestSupport", package: "HaloCore"),
            ]
        ),

        .target(
            name: "FeatureBotActivity",
            dependencies: [
                "HaloDesignSystem",
                .product(name: "HaloApplication", package: "HaloCore"),
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
            ],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "FeatureBotActivityTests",
            dependencies: [
                "FeatureBotActivity",
                .product(name: "HaloTestSupport", package: "HaloCore"),
            ]
        ),

        .target(
            name: "FeatureSettings",
            dependencies: [
                "HaloDesignSystem",
                .product(name: "HaloApplication", package: "HaloCore"),
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
            ],
            resources: [.copy("Resources/acknowledgements.csv"), .process("Resources/Localizable.xcstrings")]
        ),
        .testTarget(
            name: "FeatureSettingsTests",
            dependencies: [
                "FeatureSettings",
                .product(name: "HaloTestSupport", package: "HaloCore"),
            ]
        ),

        .target(
            name: "FeatureLifeShare",
            dependencies: [
                "HaloDesignSystem",
                "HaloLifeRendering",
                .product(name: "HaloApplication", package: "HaloCore"),
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
            ],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "FeatureLifeShareTests",
            dependencies: [
                "FeatureLifeShare",
                .product(name: "HaloTestSupport", package: "HaloCore"),
            ]
        ),

        .target(
            name: "FeatureCards",
            dependencies: [
                "HaloDesignSystem",
                "HaloCardRendering",
                .product(name: "HaloApplication", package: "HaloCore"),
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
            ],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "FeatureCardsTests",
            dependencies: [
                "FeatureCards",
                .product(name: "HaloTestSupport", package: "HaloCore"),
            ]
        ),
        .target(
            name: "FeatureCoin",
            dependencies: [
                "HaloDesignSystem",
                .product(name: "HaloApplication", package: "HaloCore"),
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
            ],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "FeatureCoinTests",
            dependencies: [
                "FeatureCoin",
                .product(name: "HaloTestSupport", package: "HaloCore"),
            ]
        ),

        // Halo Badge (ADR-0033): a room's collection, pending awards, management, awarding and history.
        .target(
            name: "FeatureHaloBadges",
            dependencies: [
                "HaloDesignSystem",
                "HaloBadgeRendering",
                .product(name: "HaloApplication", package: "HaloCore"),
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
            ],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "FeatureHaloBadgesTests",
            dependencies: [
                "FeatureHaloBadges",
                "HaloBadgeRendering",
                .product(name: "HaloApplication", package: "HaloCore"),
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
                .product(name: "HaloTestSupport", package: "HaloCore"),
            ]
        ),

        .testTarget(
            name: "HaloVisualRegressionTests",
            dependencies: [
                "HaloDesignSystem",
                "HaloBotRendering",
                "FeatureOnboarding",
                "FeatureRoomList",
                "FeatureTimeline",
                "FeatureRoomDetails",
                "FeatureSettings",
                .product(name: "HaloApplication", package: "HaloCore"),
                .product(name: "HaloDomain", package: "HaloCore"),
                .product(name: "HaloFoundation", package: "HaloCore"),
                .product(name: "HaloTestSupport", package: "HaloCore"),
            ],
            resources: [.process("Baselines")]
        ),
    ]
)
