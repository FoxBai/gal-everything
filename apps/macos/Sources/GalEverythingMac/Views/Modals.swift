import SwiftUI

struct BacklogModalView: View {
    @Environment(\.dismiss) private var dismiss
    let entries: [BacklogEntry]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("对话履历（Backlog）", systemImage: "text.alignleft")
                    .playerFont(.headline)
                Spacer()
                Button("关闭") { dismiss() }
            }
            .padding(16)
            Divider()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(entries.reversed()) { e in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(e.speaker_name.isEmpty ? "旁白" : e.speaker_name)
                                .playerFont(.caption, weight: .bold)
                                .foregroundStyle(Color(hex: "#FF7AA2"))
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

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label(isLoadMode ? "读取存档（Load）" : "保存进度（Save）", systemImage: "tray.full.fill")
                    .playerFont(.headline)
                Spacer()
                Button("关闭") { dismiss() }
            }
            .padding(16)
            Divider()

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
                                Text(existing?.previewText ?? "点击保存当前剧情与答题状态")
                                    .playerFont(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            if isLoadMode {
                                Button("读取") {
                                    if let s = existing {
                                        app.loadFromSlot(s)
                                        dismiss()
                                    }
                                }
                                .disabled(existing == nil)
                                .buttonStyle(.borderedProminent)
                            } else {
                                Button(existing == nil ? "保存" : "覆盖") {
                                    if app.saveToSlot(slotNum) { dismiss() }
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
        .frame(width: 560, height: 480)
    }
}
