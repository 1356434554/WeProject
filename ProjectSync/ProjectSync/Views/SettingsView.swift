import SwiftUI
import AppKit

/// 设置页面 — 版本号、一键更新、修改名字
struct SettingsView: View {
    @EnvironmentObject var projectVM: ProjectViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var editName: String = ""
    @State private var checkingUpdate = false
    @State private var updateAvailable = false
    @State private var newVersion = ""
    @State private var releaseNote = ""
    @State private var downloadURL = ""
    @State private var updateResult: String? = nil
    @State private var isDownloading = false
    @State private var downloadProgress: String = ""

    static let currentVersion = "1.8.0"

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "gearshape")
                .font(.system(size: 36))
                .foregroundStyle(.gray)

            Text("设置")
                .font(.title3.weight(.semibold))

            VStack(spacing: 16) {
                // 用户名
                VStack(alignment: .leading, spacing: 4) {
                    Text("你的名字")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    HStack {
                        TextField("输入你的名字", text: $editName)
                            .textFieldStyle(.roundedBorder)
                        Button("保存") {
                            let name = editName.trimmingCharacters(in: .whitespaces)
                            if !name.isEmpty {
                                projectVM.userDisplayName = name
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(editName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }

                Divider()

                // 版本 + 更新
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("当前版本")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text("v\(Self.currentVersion)")
                            .font(.system(size: 14, weight: .semibold, design: .monospaced))
                    }
                    Spacer()

                    if updateAvailable {
                        // 有新版本 → 显示更新按钮
                        Button {
                            downloadAndInstall()
                        } label: {
                            HStack(spacing: 4) {
                                if isDownloading {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Image(systemName: "arrow.down.circle.fill")
                                }
                                Text(isDownloading ? downloadProgress : "更新到 v\(newVersion)")
                            }
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.orange)
                            .cornerRadius(6)
                        }
                        .buttonStyle(.plain)
                        .disabled(isDownloading)
                    } else {
                        Button {
                            checkForUpdate()
                        } label: {
                            HStack(spacing: 4) {
                                if checkingUpdate {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Image(systemName: "arrow.clockwise")
                                }
                                Text("检查更新")
                            }
                            .font(.system(size: 12))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(checkingUpdate)
                    }
                }

                // 更新说明
                if updateAvailable && !releaseNote.isEmpty {
                    Text(releaseNote)
                        .font(.system(size: 11))
                        .foregroundStyle(.orange)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.orange.opacity(0.08))
                        .cornerRadius(6)
                }

                if let result = updateResult {
                    Text(result)
                        .font(.system(size: 11))
                        .foregroundStyle(result.contains("✅") ? .green : .orange)
                }

                Divider()

                // 服务器信息
                VStack(alignment: .leading, spacing: 4) {
                    Text("同步服务器")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    HStack {
                        Text(ServerSyncManager.serverURL)
                            .font(.system(size: 12, design: .monospaced))
                        Spacer()
                        Circle()
                            .fill(projectVM.isConnected ? Color.green : Color.orange)
                            .frame(width: 8, height: 8)
                        Text(projectVM.isConnected ? "已连接" : "离线")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("本地 Agent API")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text("http://localhost:9801/api/")
                        .font(.system(size: 12, design: .monospaced))
                }
            }

            Button("关闭") { dismiss() }
                .buttonStyle(.bordered)
        }
        .padding(20)
        .frame(width: 340)
        .onAppear {
            editName = projectVM.userDisplayName
            // 打开设置页时自动检查一次
            checkForUpdate()
        }
    }

    // MARK: - 检查更新

    private func checkForUpdate() {
        checkingUpdate = true
        updateResult = nil
        updateAvailable = false

        Task {
            guard let url = URL(string: "\(ServerSyncManager.httpBase)/api/version") else {
                updateResult = "检查失败"
                checkingUpdate = false
                return
            }
            do {
                let (data, response) = try await URLSession.shared.data(from: url)
                if let httpResp = response as? HTTPURLResponse, httpResp.statusCode == 200,
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    let serverVer = json["clientVersion"] as? String ?? Self.currentVersion

                    if serverVer != Self.currentVersion {
                        newVersion = serverVer
                        releaseNote = json["releaseNote"] as? String ?? ""
                        downloadURL = json["downloadMac"] as? String ?? ""
                        updateAvailable = true
                    } else {
                        updateResult = "✅ 已是最新版本"
                    }
                } else {
                    updateResult = "✅ 已是最新版本"
                }
            } catch {
                updateResult = "连接失败: \(error.localizedDescription)"
            }
            checkingUpdate = false
        }
    }

    // MARK: - 下载并安装

    private func downloadAndInstall() {
        guard !downloadURL.isEmpty, let url = URL(string: downloadURL) else {
            updateResult = "下载地址无效"
            return
        }

        isDownloading = true
        downloadProgress = "下载中..."

        Task {
            do {
                let (tempURL, _) = try await URLSession.shared.download(from: url)

                // 移动到 Downloads 目录
                let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first!
                let destURL = downloads.appendingPathComponent("ProjectSync-Mac.dmg")

                // 删除旧文件
                try? FileManager.default.removeItem(at: destURL)
                try FileManager.default.moveItem(at: tempURL, to: destURL)

                downloadProgress = "下载完成!"

                // 打开 DMG
                NSWorkspace.shared.open(destURL)

                updateResult = "✅ 已下载到 Downloads 文件夹并打开，请拖入 Applications 覆盖安装"
                isDownloading = false

            } catch {
                downloadProgress = ""
                updateResult = "下载失败: \(error.localizedDescription)"
                isDownloading = false
            }
        }
    }
}
