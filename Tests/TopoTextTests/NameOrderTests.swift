@testable import TopoText
import Foundation
import Testing

/// Tests of the order of named things.
///
/// The order follows the language and region of the machine.
/// Each expected order here was checked on macOS 27 with `localizedStandardCompare(_:)`,
/// using every locale that Foundation lists as both the language and the region,
/// and every locale except `en_US_POSIX` gave it.
/// That locale puts all capital letters before small letters, and a person can't choose it as a language.
/// The names avoid letters whose place differs between languages.
/// For example, Hawaiian puts every vowel before every consonant,
/// and Estonian puts "z" between "s" and "t".
@Suite struct NameOrderTests {
    let folder: NotesFolder
    let store: Store

    init() throws {
        folder = try NotesFolder.current()
        store = Store(root: folder.root)
        // Rows are inserted out of order, so that only the sort can put them in order.
        // The fixture already has the account "iCloud" (row 1) and its folders.
        try folder.execute(
            """
            INSERT INTO ZICCLOUDSYNCINGOBJECT (Z_PK, Z_ENT, ZIDENTIFIER, ZNAME) VALUES
                (1001, 14, 'ACCOUNT-4', 'work 10'),
                (1002, 14, 'ACCOUNT-3', 'Work 2'),
                (1003, 14, 'ACCOUNT-2', 'Études'),
                (1004, 14, 'ACCOUNT-6', 'Outlook'),
                (1005, 14, 'ACCOUNT-5', 'Outlook');
            INSERT INTO ZICCLOUDSYNCINGOBJECT (Z_PK, Z_ENT, ZIDENTIFIER, ZTITLE2, ZOWNER, ZFOLDERTYPE, ZSMARTFOLDERQUERYJSON) VALUES
                (1010, 15, 'FOLDER-E-1', 'Recipes 10', 1003, 0, NULL),
                (1011, 15, 'FOLDER-E-2', 'recipes 2', 1003, 0, NULL),
                (1012, 15, 'FOLDER-E-3', 'Travel', 1003, 0, NULL),
                (1013, 15, 'TrashFolder-E', 'Recently Deleted', 1003, 1, NULL),
                (1014, 15, 'FOLDER-E-4', 'Éclairs', 1003, 0, NULL),
                (1015, 15, 'FOLDER-E-NOTES-B', 'Notes', 1003, 0, NULL),
                (1016, 15, 'FOLDER-E-NOTES-A', 'Notes', 1003, 0, NULL),
                (1020, 15, 'SMART-E-1', 'List 10', 1003, 0, '{"pinned":true}'),
                (1021, 15, 'SMART-E-2', 'list 2', 1003, 0, '{"pinned":true}'),
                (1022, 15, 'SMART-E-3', 'Éclairs', 1003, 0, '{"pinned":true}'),
                (1023, 15, 'SMART-E-5', 'Pinned', 1003, 0, '{"pinned":true}'),
                (1024, 15, 'SMART-E-4', 'Pinned', 1003, 0, '{"pinned":true}');
            """
        )
    }

    // MARK: Names

    @Test(
        "Names are ordered as Finder orders them",
        arguments: [
            // Case
            (["cherry", "Banana", "apple"], ["apple", "Banana", "cherry"]),
            // Numbers
            (["Item 10", "Item 2", "Item 1"], ["Item 1", "Item 2", "Item 10"]),
            // Diacritics
            (["Opal", "Éclair", "Apple"], ["Apple", "Éclair", "Opal"]),
        ]
    )
    func names(_ names: [String], expected: [String]) {
        #expect(names.sorted { NameOrder($0) < NameOrder($1) } == expected)
    }

    @Test("A missing name sorts as an empty name, first")
    func missingName() {
        #expect(NameOrder(nil) == NameOrder(""))
        #expect(NameOrder(nil) < NameOrder("apple"))
    }

    // MARK: Lists

    @Test("Accounts are ordered by name, then by identifier")
    func accounts() async throws {
        let accounts = try await store.accounts()
        #expect(accounts.map(\.name) == ["Études", "iCloud", "Outlook", "Outlook", "Work 2", "work 10"])
        #expect(accounts.map(\.id.description) == ["ACCOUNT-2", "ACCOUNT-1", "ACCOUNT-5", "ACCOUNT-6", "ACCOUNT-3", "ACCOUNT-4"])
    }

    @Test("Folders are ordered by account name, with Recently Deleted last, then by name, then by identifier")
    func folders() async throws {
        let folders = try await store.folders()
        #expect(folders.map(\.account?.name) == Array(repeating: "Études", count: 7) + Array(repeating: "iCloud", count: 4))
        #expect(
            folders.map(\.name) == [
                "Éclairs", "Notes", "Notes", "recipes 2", "Recipes 10", "Travel", "Recently Deleted",
                "Desserts", "Notes", "Recipes", "Recently Deleted",
            ]
        )
        #expect(folders[1].id == .id("FOLDER-E-NOTES-A"))
        #expect(folders[2].id == .id("FOLDER-E-NOTES-B"))
        #expect(folders.map(\.isRecentlyDeleted) == [false, false, false, false, false, false, true, false, false, false, true])
    }

    @Test("Folders of accounts with the same name stay together, each with Recently Deleted last")
    func foldersOfAccountsWithTheSameName() async throws {
        // Both "Outlook" accounts get a folder and a Recently Deleted folder.
        try folder.execute(
            """
            INSERT INTO ZICCLOUDSYNCINGOBJECT (Z_PK, Z_ENT, ZIDENTIFIER, ZTITLE2, ZOWNER, ZFOLDERTYPE, ZSMARTFOLDERQUERYJSON) VALUES
                (1030, 15, 'FOLDER-O6-1', 'Archive', 1004, 0, NULL),
                (1031, 15, 'TrashFolder-O6', 'Recently Deleted', 1004, 1, NULL),
                (1032, 15, 'FOLDER-O5-1', 'Zebra', 1005, 0, NULL),
                (1033, 15, 'TrashFolder-O5', 'Recently Deleted', 1005, 1, NULL),
                (1034, 15, 'SMART-O6-1', 'Archive', 1004, 0, '{"pinned":true}'),
                (1035, 15, 'SMART-O5-1', 'Zebra', 1005, 0, '{"pinned":true}');
            """
        )
        let folders = try await store.folders().filter { $0.account?.name == "Outlook" }
        #expect(folders.map(\.id.description) == ["FOLDER-O5-1", "TrashFolder-O5", "FOLDER-O6-1", "TrashFolder-O6"])
        let smartFolders = try await store.smartFolders().filter { $0.account?.name == "Outlook" }
        #expect(smartFolders.map(\.id.description) == ["SMART-O5-1", "SMART-O6-1"])
    }

    @Test("Smart folders are ordered by account name, then by name, then by identifier")
    func smartFolders() async throws {
        let smartFolders = try await store.smartFolders()
        #expect(smartFolders.map(\.account?.name) == Array(repeating: "Études", count: 5) + Array(repeating: "iCloud", count: 2))
        #expect(smartFolders.map(\.name) == ["Éclairs", "list 2", "List 10", "Pinned", "Pinned", "Pinned", "Tagged"])
        #expect(
            smartFolders.map(\.id.description) == [
                "SMART-E-3", "SMART-E-2", "SMART-E-1", "SMART-E-4", "SMART-E-5", "FOLDER-SMART-2", "FOLDER-SMART",
            ]
        )
    }
}
