import XCTest
@testable import ProjectSync

final class ProjectSyncTests: XCTestCase {

    // MARK: - CodeGenerator Tests

    func testCodeGeneratorLength() {
        let code = CodeGenerator.generate()
        XCTAssertEqual(code.count, 6)
    }

    func testCodeGeneratorCharset() {
        let validChars = Set("ABCDEFGHJKMNPQRSTUVWXYZ23456789")
        for _ in 0..<100 {
            let code = CodeGenerator.generate()
            XCTAssertTrue(code.allSatisfy { validChars.contains($0) })
        }
    }

    func testCodeGeneratorUniqueness() {
        let codes = Set((0..<1000).map { _ in CodeGenerator.generate() })
        // 极大概率全部唯一 (30^6 = 729M 组合)
        XCTAssertEqual(codes.count, 1000)
    }

    func testCodeValidation() {
        XCTAssertTrue(CodeGenerator.isValid("ABC234"))
        XCTAssertTrue(CodeGenerator.isValid("XYZHJK"))
        XCTAssertFalse(CodeGenerator.isValid("ABC23"))   // 太短
        XCTAssertFalse(CodeGenerator.isValid("ABC234X")) // 太长
        XCTAssertFalse(CodeGenerator.isValid("ABC2O4"))  // 包含 O
        XCTAssertFalse(CodeGenerator.isValid("abc234"))  // 小写
        XCTAssertFalse(CodeGenerator.isValid("ABC10L"))  // 包含 1, 0, L
    }

    func testCodeFormatted() {
        XCTAssertEqual(CodeGenerator.formatted("ABC234"), "ABC-234")
    }

    // MARK: - LamportTimestamp Tests

    func testTimestampComparison() {
        let t1 = LamportTimestamp(counter: 1, peerId: "a")
        let t2 = LamportTimestamp(counter: 2, peerId: "a")
        XCTAssertTrue(t1 < t2)
    }

    func testTimestampTiebreaker() {
        let t1 = LamportTimestamp(counter: 5, peerId: "a")
        let t2 = LamportTimestamp(counter: 5, peerId: "b")
        XCTAssertTrue(t1 < t2)  // "a" < "b"
    }

    func testTimestampMerge() {
        var local = LamportTimestamp(counter: 3, peerId: "local")
        let remote = LamportTimestamp(counter: 7, peerId: "remote")
        local.merge(with: remote)
        XCTAssertEqual(local.counter, 8)  // max(3, 7) + 1
    }

    // MARK: - SyncMessage Encoding Tests

    func testSyncMessageHelloRoundtrip() throws {
        let original = SyncMessage.hello(peerId: "abc123", projectCode: "XYZ789", displayName: "Test")
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(SyncMessage.self, from: data)

        if case .hello(let peerId, let code, let name) = decoded {
            XCTAssertEqual(peerId, "abc123")
            XCTAssertEqual(code, "XYZ789")
            XCTAssertEqual(name, "Test")
        } else {
            XCTFail("Decoded message type mismatch")
        }
    }

    func testSyncMessageUpdateRoundtrip() throws {
        let update = FieldUpdate(
            id: UUID(),
            entityType: .requirement,
            entityId: UUID(),
            field: "status",
            value: .string("developing"),
            timestamp: LamportTimestamp(counter: 42, peerId: "test"),
            senderId: "test"
        )
        let original = SyncMessage.update(update)
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(SyncMessage.self, from: data)

        if case .update(let decodedUpdate) = decoded {
            XCTAssertEqual(decodedUpdate.field, "status")
            XCTAssertEqual(decodedUpdate.value.stringValue, "developing")
            XCTAssertEqual(decodedUpdate.timestamp.counter, 42)
        } else {
            XCTFail("Decoded message type mismatch")
        }
    }

    // MARK: - CodableValue Tests

    func testCodableValueString() throws {
        let value = CodableValue.string("hello")
        let data = try JSONEncoder().encode(value)
        let decoded = try JSONDecoder().decode(CodableValue.self, from: data)
        XCTAssertEqual(decoded.stringValue, "hello")
    }

    func testCodableValueInt() throws {
        let value = CodableValue.int(42)
        let data = try JSONEncoder().encode(value)
        let decoded = try JSONDecoder().decode(CodableValue.self, from: data)
        XCTAssertEqual(decoded.intValue, 42)
    }

    // MARK: - Project Model Tests

    func testProjectProgress() {
        let now = LamportTimestamp(counter: 1, peerId: "test")
        let project = Project(
            id: UUID(),
            name: "Test",
            code: "ABC234",
            milestones: [],
            requirements: [
                Requirement(id: UUID(), title: "R1", description: "", assignee: "", status: .completed, priority: .p1, milestoneId: nil, fieldTimestamps: ["status": now], createdAt: Date()),
                Requirement(id: UUID(), title: "R2", description: "", assignee: "", status: .developing, priority: .p2, milestoneId: nil, fieldTimestamps: ["status": now], createdAt: Date()),
                Requirement(id: UUID(), title: "R3", description: "", assignee: "", status: .todo, priority: .p3, milestoneId: nil, fieldTimestamps: ["status": now], createdAt: Date()),
                Requirement(id: UUID(), title: "R4", description: "", assignee: "", status: .completed, priority: .p0, milestoneId: nil, fieldTimestamps: ["status": now], createdAt: Date()),
            ],
            createdAt: Date(),
            version: 1
        )
        XCTAssertEqual(project.progress, 0.5)  // 2/4
    }

    // MARK: - Persistence Tests

    func testPersistenceSaveAndLoad() {
        let project = Project(
            id: UUID(),
            name: "持久化测试",
            code: "TST999",
            milestones: [],
            requirements: [],
            createdAt: Date(),
            version: 1
        )

        PersistenceManager.shared.save(project)
        let loaded = PersistenceManager.shared.load(code: "TST999")

        XCTAssertNotNil(loaded)
        XCTAssertEqual(loaded?.name, "持久化测试")
        XCTAssertEqual(loaded?.code, "TST999")

        // 清理
        PersistenceManager.shared.delete(code: "TST999")
    }
}
