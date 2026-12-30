import Foundation

@testable import FnSwitch

/// Only sample labels and system apps are used for the public screenshots.
enum PreviewData {
    static var apps: [AppRow] {
        let paths = [
            "/System/Library/CoreServices/Finder.app", "/System/Applications/Notes.app",
            "/System/Applications/Calendar.app", "/System/Applications/Maps.app",
        ]
        return paths.compactMap { path in
            guard let app = try? Destination.local(URL(fileURLWithPath: path)) else { return nil }
            return AppRow(destination: app, running: app.bundleID == "com.apple.finder")
        }
    }
}

extension PreviewData {
    static var desktops: [Choice] {
        get throws {
            try DesktopList(
                displays: [
                    [
                        "Display Identifier": "sample",
                        "Current Space": ["ManagedSpaceID": UInt64(101)],
                        "Spaces": [101, 102, 103].map { ["ManagedSpaceID": UInt64($0), "type": 0] as [String: Any] },
                    ]
                ]
            ).choices
        }
    }

    static var session: Destination {
        get throws {
            try .session(exampleID, title: L10n.language == "ko" ? "메뉴 막대 검색 추가" : "Add search to the menu bar")
        }
    }

    static var chrome: [Choice] {
        if L10n.language == "ko" { return DemoChrome.sample.choices }
        let work = ChromeTabs.Window(id: "11", position: 1, name: "Work")
        let home = ChromeTabs.Window(id: "13", position: 2, name: "Personal")
        return ChromeTabs(
            run: "browser1",
            rows: [
                DemoChrome.tab("42", "Launch calendar", "https://calendar.example.com", work, 2, selected: true),
                DemoChrome.tab("24", "Team notes", "https://notes.example.com/team", work, 1),
                DemoChrome.tab("60", "Design review", "https://design.example.com", work, 3),
                DemoChrome.tab("81", "Trip planner", "https://map.example.com", home, 1, selected: true),
                DemoChrome.tab("97", "Reading list", "https://reading.example.com", home, 2),
            ]
        ).choices
    }

    static var meridian: [Choice] {
        if L10n.language == "ko" { return DemoTabs.example.choices }
        return MeridianTabs(
            run: "run1",
            spaces: [.init(id: "a", name: "Work", active: true), .init(id: "b", name: "Personal", active: false)],
            rows: [
                DemoTabs.tab(
                    DemoTabs.starID, title: "Reading list", url: "https://read.example.com", space: nil,
                    zone: "favorite"),
                DemoTabs.tab(
                    "19", title: "Product roadmap", url: "https://plan.example.com", zone: "pinned", folder: "Product"),
                DemoTabs.tab("24", title: "Standup notes", url: "https://docs.example.com", active: true),
                DemoTabs.tab("48", title: "Design review", url: "https://design.example.com"),
                DemoTabs.tab("58", title: "Trip planner", url: "https://map.example.com", space: "b"),
            ],
            sidebar: [
                .init(id: "19", title: "Product roadmap", zone: "open"),
                .init(id: DemoTabs.starID, title: "Reading list", zone: "pinned"),
                .init(id: DemoTabs.folderID, title: "Product roadmap", zone: "pinned"),
            ]
        ).choices
    }
}
