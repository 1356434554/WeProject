import Foundation

/// 持久化管理器 - JSON 文件读写
final class PersistenceManager {
    static let shared = PersistenceManager()

    private let fileManager = FileManager.default
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    /// 数据存储目录
    private var storageDirectory: URL {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent(Constants.Persistence.directoryName, isDirectory: true)
        try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// 项目文件目录
    private var projectsDirectory: URL {
        let dir = storageDirectory.appendingPathComponent("projects", isDirectory: true)
        try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private init() {
        encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
    }

    // MARK: - 保存

    /// 保存项目 (原子写入)
    func save(_ project: Project) {
        let fileURL = projectsDirectory.appendingPathComponent("\(project.code).json")
        let tmpURL = fileURL.appendingPathExtension("tmp")

        do {
            let data = try encoder.encode(project)
            try data.write(to: tmpURL, options: .atomic)
            // 原子替换
            if fileManager.fileExists(atPath: fileURL.path) {
                _ = try fileManager.replaceItemAt(fileURL, withItemAt: tmpURL)
            } else {
                try fileManager.moveItem(at: tmpURL, to: fileURL)
            }
            // 记录最后使用的项目码
            UserDefaults.standard.set(project.code, forKey: "lastProjectCode")
        } catch {
            print("[PersistenceManager] 保存失败: \(error)")
            try? fileManager.removeItem(at: tmpURL)
        }
    }

    // MARK: - 加载

    /// 加载指定项目码的项目
    func load(code: String) -> Project? {
        let fileURL = projectsDirectory.appendingPathComponent("\(code).json")
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? decoder.decode(Project.self, from: data)
    }

    /// 加载上次使用的项目
    func loadLastProject() -> Project? {
        guard let code = UserDefaults.standard.string(forKey: "lastProjectCode") else { return nil }
        return load(code: code)
    }

    /// 列出所有本地项目
    func listProjects() -> [Project] {
        guard let files = try? fileManager.contentsOfDirectory(at: projectsDirectory, includingPropertiesForKeys: nil) else {
            return []
        }
        return files
            .filter { $0.pathExtension == "json" }
            .compactMap { url in
                guard let data = try? Data(contentsOf: url) else { return nil }
                return try? decoder.decode(Project.self, from: data)
            }
            .sorted { $0.createdAt > $1.createdAt }
    }

    // MARK: - 删除

    /// 删除项目文件
    func delete(code: String) {
        let fileURL = projectsDirectory.appendingPathComponent("\(code).json")
        try? fileManager.removeItem(at: fileURL)
    }
}
