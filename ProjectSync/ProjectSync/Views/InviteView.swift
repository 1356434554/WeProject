import SwiftUI
import AppKit

/// 邀请他人加入项目弹窗
struct InviteView: View {
    @EnvironmentObject var projectVM: ProjectViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "person.2.badge.gearshape")
                .font(.system(size: 36))
                .foregroundStyle(.blue)

            Text("邀请他人加入")
                .font(.title3.weight(.semibold))

            if let project = projectVM.currentProject {
                Text("将下方邀请码发给团队成员，对方打开 ProjectSync 后输入即可加入")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                // 邀请码大字显示
                VStack(spacing: 8) {
                    Text(CodeGenerator.formatted(project.code))
                        .font(.system(size: 36, weight: .bold, design: .monospaced))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 14)
                        .background(Color.accentColor.opacity(0.08))
                        .cornerRadius(12)

                    Text("项目: \(project.name)")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }

                // 复制按钮
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(project.code, forType: .string)
                    copied = true
                    // 2 秒后恢复
                    Task {
                        try? await Task.sleep(for: .seconds(2))
                        copied = false
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        Text(copied ? "已复制" : "复制邀请码")
                    }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(copied ? Color.green : Color.accentColor)
                    .cornerRadius(8)
                }
                .buttonStyle(.plain)
            }

            Button("关闭") { dismiss() }
                .buttonStyle(.bordered)
        }
        .padding(24)
        .frame(width: 280)
    }
}
