import Foundation
import Testing
import SlateCore
@testable import SessionStore

@Suite struct SessionStoreTests {
    private func makeStore() -> SessionStore {
        SessionStore(directory: FileManager.default.temporaryDirectory.appending(path: "slate-tests-\(UUID().uuidString)"))
    }

    @Test func roundTripsSnapshotAndBuffers() throws {
        let store = makeStore()
        let id = UUID()
        let record = TabRecord(
            id: id, bookmark: nil, filePath: nil, hasBuffer: true, isDirty: true,
            encoding: .utf8, lineEnding: .crlf, indentation: .default,
            selectionLocation: 3, selectionLength: 2, fileModificationDate: nil
        )
        try store.saveSnapshot(SessionSnapshot(tabs: [record], selectedTabID: id))
        try store.saveBuffer(id, text: "scratch ✓\nline 2")

        #expect(store.loadSnapshot() == SessionSnapshot(tabs: [record], selectedTabID: id))
        #expect(store.loadBuffer(id) == "scratch ✓\nline 2")
    }

    @Test func prunesOrphanBuffers() throws {
        let store = makeStore()
        let keep = UUID(), drop = UUID()
        try store.saveBuffer(keep, text: "a")
        try store.saveBuffer(drop, text: "b")
        store.pruneBuffers(keeping: [keep])
        #expect(store.loadBuffer(keep) == "a")
        #expect(store.loadBuffer(drop) == nil)
    }

    @Test func missingSnapshotIsNil() {
        #expect(makeStore().loadSnapshot() == nil)
    }
}
