import SwiftUI

/// 单条需求行视图 — 支持展开查看详情、双击编辑
struct RequirementRowView: View {
    let requirement: Requirement
    @EnvironmentObject var projectVM: ProjectViewModel
    @State private var isHovered = false
    @State private var isExpanded = false

    // 编辑状态
    @State private var isEditingTitle = false
    @State private var isEditingDesc = false
    @State private var isEditingAssignees = false
    @State private var editTitle = ""
    @State private var editDesc = ""
    @State private var editAssignees: Set<String> = []
    @State private var customAssignee = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 主行
            HStack(spacing: 8) {
                priorityBadge

                VStack(alignment: .leading, spacing: 3) {
                    // 标题（双击编辑）
                    if isEditingTitle {
                        TextField("需求标题", text: $editTitle, onCommit: {
                            if !editTitle.isEmpty {
                                projectVM.updateRequirementTitle(requirement.id, title: editTitle)
                            }
                            isEditingTitle = false
                        })
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12))
                    } else {
                        Text(requirement.title)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(isExpanded ? nil : 1)
                            .onTapGesture(count: 2) {
                                editTitle = requirement.title
                                isEditingTitle = true
                            }
                    }

                    HStack(spacing: 6) {
                        // 负责人
                        if !requirement.assignees.isEmpty {
                            HStack(spacing: 2) {
                                Image(systemName: requirement.assignees.count > 1 ? "person.2.fill" : "person.fill")
                                    .font(.system(size: 8))
                                Text(requirement.assignees.joined(separator: "、"))
                                    .font(.system(size: 10))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(.secondary)
                        }
                        statusPill
                    }
                }

                Spacer()

                // 展开/收起指示
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 9))
                    .foregroundStyle(.tertiary)

                if isHovered {
                    quickActions
                        .transition(.opacity)
                }
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 8)

            // 展开详情区域
            if isExpanded {
                expandedContent
                    .padding(.horizontal, 8)
                    .padding(.bottom, 10)
                    .padding(.leading, 24)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background(Color.primary.opacity(isHovered ? 0.04 : isExpanded ? 0.02 : 0))
        .cornerRadius(6)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) { isHovered = hovering }
        }
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.2)) { isExpanded.toggle() }
        }
        .contextMenu { contextMenuContent }
    }

    // MARK: - 展开内容

    private var expandedContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider().opacity(0.3)

            // 描述（双击编辑）
            VStack(alignment: .leading, spacing: 2) {
                Text("描述")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.tertiary)

                if isEditingDesc {
                    TextEditor(text: $editDesc)
                        .font(.system(size: 11))
                        .frame(minHeight: 40, maxHeight: 80)
                        .cornerRadius(4)
                        .overlay(
                            HStack {
                                Spacer()
                                VStack {
                                    Spacer()
                                    Button("保存") {
                                        projectVM.updateRequirementDescription(requirement.id, description: editDesc)
                                        isEditingDesc = false
                                    }
                                    .font(.system(size: 10))
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.mini)
                                    .padding(4)
                                }
                            }
                        )
                } else {
                    Text(requirement.description.isEmpty ? "暂无描述（双击添加）" : requirement.description)
                        .font(.system(size: 11))
                        .foregroundStyle(requirement.description.isEmpty ? .tertiary : .secondary)
                        .onTapGesture(count: 2) {
                            editDesc = requirement.description
                            isEditingDesc = true
                        }
                }
            }

            // 负责人（双击编辑）
            VStack(alignment: .leading, spacing: 4) {
                Text("负责人")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.tertiary)

                if isEditingAssignees {
                    assigneeEditor
                } else {
                    HStack(spacing: 4) {
                        ForEach(requirement.assignees, id: \.self) { name in
                            Text(name)
                                .font(.system(size: 10))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.accentColor.opacity(0.12))
                                .cornerRadius(8)
                        }
                        if requirement.assignees.isEmpty {
                            Text("未指定（双击编辑）")
                                .font(.system(size: 10))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .onTapGesture(count: 2) {
                        editAssignees = Set(requirement.assignees)
                        isEditingAssignees = true
                    }
                }
            }

            // 元信息
            HStack(spacing: 12) {
                Label(requirement.createdBy.isEmpty ? "未知" : requirement.createdBy, systemImage: "person.badge.plus")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                Label(requirement.createdAt.formatted(.dateTime.month().day().hour().minute()), systemImage: "clock")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }
        }
    }

    // MARK: - 负责人编辑器

    private var assigneeEditor: some View {
        VStack(alignment: .leading, spacing: 4) {
            // 已选
            FlowLayout(spacing: 4) {
                ForEach(Array(editAssignees).sorted(), id: \.self) { name in
                    HStack(spacing: 2) {
                        Text(name).font(.system(size: 10))
                        Image(systemName: "xmark").font(.system(size: 7, weight: .bold))
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .foregroundStyle(.white)
                    .background(Color.accentColor)
                    .cornerRadius(8)
                    .onTapGesture { editAssignees.remove(name) }
                }

                // 可选成员
                ForEach(projectVM.allAssignees.filter { !editAssignees.contains($0) }, id: \.self) { name in
                    Text(name)
                        .font(.system(size: 10))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Color.primary.opacity(0.06))
                        .cornerRadius(8)
                        .onTapGesture { editAssignees.insert(name) }
                }
            }

            HStack {
                TextField("添加新人", text: $customAssignee)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 10))
                    .onSubmit {
                        let name = customAssignee.trimmingCharacters(in: .whitespaces)
                        if !name.isEmpty { editAssignees.insert(name) }
                        customAssignee = ""
                    }
                Button("确定") {
                    projectVM.updateRequirementAssignees(requirement.id, assignees: Array(editAssignees))
                    isEditingAssignees = false
                }
                .font(.system(size: 10))
                .buttonStyle(.borderedProminent)
                .controlSize(.mini)
            }
        }
    }

    // MARK: - Priority Badge

    private var priorityBadge: some View {
        Text(requirement.priority.label)
            .font(.system(size: 9, weight: .bold, design: .monospaced))
            .foregroundStyle(requirement.priority.color)
            .frame(width: 22, height: 16)
            .background(requirement.priority.color.opacity(0.15))
            .cornerRadius(3)
    }

    // MARK: - Status Pill

    private var statusPill: some View {
        HStack(spacing: 3) {
            Image(systemName: requirement.status.icon)
                .font(.system(size: 8))
            Text(requirement.status.label)
                .font(.system(size: 10, weight: .medium))
        }
        .foregroundStyle(requirement.status.color)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(requirement.status.color.opacity(0.12))
        .cornerRadius(4)
    }

    // MARK: - Quick Actions

    private var quickActions: some View {
        HStack(spacing: 4) {
            Button {
                projectVM.updateRequirementStatus(requirement.id, status: requirement.status.next)
            } label: {
                Image(systemName: "arrow.right.circle")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("切换到: \(requirement.status.next.label)")

            Button {
                projectVM.deleteRequirement(requirement.id)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 11))
                    .foregroundStyle(.red.opacity(0.7))
            }
            .buttonStyle(.plain)
            .help("删除")
        }
    }

    // MARK: - Context Menu

    @ViewBuilder
    private var contextMenuContent: some View {
        Menu("切换状态") {
            ForEach(RequirementStatus.allCases, id: \.self) { status in
                Button {
                    projectVM.updateRequirementStatus(requirement.id, status: status)
                } label: {
                    HStack {
                        Image(systemName: status.icon)
                        Text(status.label)
                        if status == requirement.status { Image(systemName: "checkmark") }
                    }
                }
            }
        }
        Divider()
        Button(role: .destructive) {
            projectVM.deleteRequirement(requirement.id)
        } label: {
            Label("删除", systemImage: "trash")
        }
    }
}
