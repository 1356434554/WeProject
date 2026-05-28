import SwiftUI
import AppKit

/// Agent 服务指南 — 一键复制 API 操作说明
struct AgentGuideView: View {
    @EnvironmentObject var projectVM: ProjectViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    private var projectCode: String { projectVM.currentProject?.code ?? "YOUR_CODE" }

    private var guideText: String {
        """
        # ProjectSync Agent API

        服务器地址: http://\(ServerSyncManager.serverURL)
        当前项目码: \(projectCode)

        ## 查看项目状态
        curl http://\(ServerSyncManager.serverURL)/api/project/\(projectCode)

        ## 添加需求（支持多负责人）
        curl -X POST http://\(ServerSyncManager.serverURL)/api/project/\(projectCode)/requirements \\
          -H "Content-Type: application/json" \\
          -d '{"title":"需求标题","assignees":["负责人1","负责人2"],"priority":0,"createdBy":"创建者名字"}'

        ## 更新需求状态 (todo/developing/testing/completed)
        curl -X PATCH http://\(ServerSyncManager.serverURL)/api/project/\(projectCode)/requirements/{id} \\
          -H "Content-Type: application/json" \\
          -d '{"status":"completed"}'

        ## 添加里程碑
        curl -X POST http://\(ServerSyncManager.serverURL)/api/project/\(projectCode)/milestones \\
          -H "Content-Type: application/json" \\
          -d '{"title":"里程碑名","targetDate":"2026-06-05T00:00:00Z","reminderDays":[3,2,1],"reminderTime":"16:00"}'

        ## 给项目所有人发全屏强提醒
        curl -X POST http://\(ServerSyncManager.serverURL)/api/project/\(projectCode)/notify \\
          -H "Content-Type: application/json" \\
          -d '{"title":"提醒标题","message":"提醒内容","fullscreen":true}'

        ## 优先级: 0=P0(紧急) 1=P1(高) 2=P2(中) 3=P3(低)
        ## 需求状态: todo / developing / testing / completed
        ## 里程碑状态: upcoming / in_progress / completed / delayed
        """
    }

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "cpu")
                .font(.system(size: 36))
                .foregroundStyle(.purple)

            Text("Agent 服务")
                .font(.title3.weight(.semibold))

            Text("复制以下 API 指南发给 AI Agent，然后直接用自然语言告诉它你的需求")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            // 预览区
            ScrollView {
                Text(guideText)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.primary)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 200)
            .background(Color.primary.opacity(0.04))
            .cornerRadius(8)

            // 操作按钮
            HStack(spacing: 12) {
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(guideText, forType: .string)
                    copied = true
                    Task { try? await Task.sleep(for: .seconds(2)); copied = false }
                } label: {
                    HStack {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        Text(copied ? "已复制" : "一键复制指南")
                    }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(copied ? Color.green : Color.purple)
                    .cornerRadius(8)
                }
                .buttonStyle(.plain)

                Button("关闭") { dismiss() }
                    .buttonStyle(.bordered)
            }
        }
        .padding(20)
        .frame(width: 400)
    }
}
