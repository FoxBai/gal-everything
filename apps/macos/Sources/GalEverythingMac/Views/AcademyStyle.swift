import SwiftUI

enum Academy {
    static let ink = Color(hex: "#162445")
    static let midnight = Color(hex: "#0F1936")
    static let rose = Color(hex: "#A83860")
    static let petal = Color(hex: "#FFC4D4")
    static let gold = Color(hex: "#EBC785")
    static let paper = Color(hex: "#FFFDF8")
    static let muted = Color(hex: "#535F77")
}

struct Portrait: View {
    @ObservedObject private var art = AssetLoader.shared
    let actor: CharacterProfile
    let size: CGFloat

    var body: some View {
        Circle().fill(actor.themeColor.opacity(0.19))
            .frame(width: size, height: size)
            .overlay {
                if let image = art.portrait(actor.id) {
                    Image(nsImage: image).resizable().scaledToFit()
                        .frame(width: size * 1.8, height: size * 2.65)
                        .offset(y: size * 0.74)
                } else {
                    Image(systemName: "person.fill").foregroundStyle(actor.themeColor)
                }
            }
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(.white.opacity(0.85), lineWidth: 1.5))
            .accessibilityHidden(true)
    }
}

/// Keep the corner motifs intact when a line wraps or the window changes width.
struct StoryPanel: View {
    @ObservedObject private var art = AssetLoader.shared
    var choice = false

    var body: some View {
        Group {
            if let image = art.interfaceImage(choice ? "choice_btn" : "dialogue_box") {
                let edge = image.size.height * 0.18
                if choice {
                    Image(nsImage: image).resizable()
                } else {
                    Image(nsImage: image)
                        .resizable(capInsets: EdgeInsets(top: edge, leading: edge, bottom: edge, trailing: edge))
                }
            } else {
                RoundedRectangle(cornerRadius: 16).fill(Academy.midnight)
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Academy.gold.opacity(0.65)))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct AcademyButton: ButtonStyle {
    var primary = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .playerFont(size: 14, weight: .semibold)
            .foregroundStyle(primary ? .white : Academy.ink)
            .padding(.horizontal, 17).frame(height: 38)
            .background(primary ? Academy.ink : Academy.ink.opacity(0.065), in: RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
            .opacity(enabled ? (configuration.isPressed ? 0.72 : 1) : 0.4)
    }
}

struct PageHeader: View {
    let title: String
    let back: String
    let action: () -> Void

    var body: some View {
        HStack {
            Button(action: action) { Label(back, systemImage: "chevron.left") }
                .buttonStyle(.plain).playerFont(size: 14, weight: .semibold)
            Spacer()
        }
        .overlay(Text(title).playerFont(size: 17, weight: .bold))
        .foregroundStyle(.white)
        .padding(.horizontal, 28).frame(height: 60)
        .background(Academy.ink)
        .overlay(alignment: .bottom) { Academy.gold.frame(height: 1) }
    }
}

struct AnswerRow: View {
    let index: Int
    let title: String
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Text("\(index + 1)").playerFont(size: 14, weight: .bold)
                    .foregroundStyle(.white).frame(width: 27, height: 27)
                    .background(hovered ? Academy.rose : Academy.ink, in: Circle())
                Text(title).playerFont(size: 16).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
            }
            .foregroundStyle(Academy.ink)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(hovered ? Academy.petal.opacity(0.3) : Academy.ink.opacity(0.055),
                        in: RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hovered = $0 }
    }
}
