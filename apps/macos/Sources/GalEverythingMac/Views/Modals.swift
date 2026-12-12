import SwiftUI

struct BacklogModalView: View {
    @Environment(\.dismiss) private var dismiss
    let entries: [BacklogEntry]

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "对话履历", back: "返回剧情") { dismiss() }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(entries.indices.reversed(), id: \.self) { index in
                        let e = entries[index]
                        VStack(alignment: .leading, spacing: 4) {
                            Text(e.speaker_name.isEmpty ? "旁白" : e.speaker_name)
                                .playerFont(.caption, weight: .bold)
                                .foregroundStyle(Color.accentColor)
                            Text(e.text)
                                .playerFont(.body)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                    }
                }
                .padding(16)
            }
        }
        .frame(width: 600, height: 500)
    }
}

struct SaveLoadModalView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    let isLoadMode: Bool
    @State private var overwriting: SaveSlot?

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: isLoadMode ? "读取存档" : "保存进度", back: "返回剧情") { dismiss() }
            if let message = app.errorBanner {
                Text(message).playerFont(.callout).foregroundStyle(.red).padding(.top, 10)
            }
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(0..<8, id: \.self) { slotNum in
                        let existing = app.savesForCurrentGame.first(where: { $0.slot == slotNum })
                        HStack(spacing: 14) {
                            Text(slotNum == 0 ? "Q" : "#\(slotNum)")
                                .font(.headline.monospaced())
                                .frame(width: 36, height: 36)
                                .background(Color(hex: "#FF7AA2").opacity(0.2), in: RoundedRectangle(cornerRadius: 8))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(existing?.chapterTitle ?? "空槽位")
                                    .playerFont(.subheadline, weight: .bold)
                                Text(existing?.previewText ?? (isLoadMode ? "此处暂无记录" : "保存当前剧情与答题状态"))
                                    .playerFont(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                if let existing {
                                    Text(existing.savedAt.formatted(date: .abbreviated, time: .shortened))
                                        .playerFont(.caption2).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if isLoadMode {
                                Button("读取") {
                                    if let s = existing, app.loadFromSlot(s) { dismiss() }
                                }
                                .disabled(existing == nil)
                                .buttonStyle(.borderedProminent)
                            } else {
                                Button(existing == nil ? "保存" : "覆盖") {
                                    if let existing { overwriting = existing }
                                    else if app.saveToSlot(slotNum) { dismiss() }
                                }
                                .buttonStyle(.borderedProminent)
                            }
                        }
                        .padding(12)
                        .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(16)
            }
        }
        .frame(width: 600, height: 510)
        .alert("覆盖已有存档？", isPresented: Binding(
            get: { overwriting != nil }, set: { if !$0 { overwriting = nil } }
        ), presenting: overwriting) { save in
            Button("取消", role: .cancel) {}
            Button("覆盖", role: .destructive) {
                if app.saveToSlot(save.slot) { dismiss() }
            }
        } message: { save in
            Text("将替换「\(save.chapterTitle)」中的这条记录。")
        }
    }
}
