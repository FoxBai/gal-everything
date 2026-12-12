import SwiftUI

/// 场景背景渲染：优先显示 `assets/pack_default/bg/<id>.jpg`，缺失时用对应时间段与氛围的渐变光影渲染
struct SceneBackdropView: View {
    @ObservedObject private var artwork = AssetLoader.shared
    let bgId: String
    let activeCg: String?

    var body: some View {
        ZStack {
            if let cg = activeCg, let img = artwork.cgImage(id: cg) {
                Image(nsImage: img)
                    .resizable()
                    .scaledToFill()
            } else if let img = artwork.bgImage(id: bgId) {
                Image(nsImage: img)
                    .resizable()
                    .scaledToFill()
            } else {
                fallbackScene(bgId)
            }
        }
        .clipped()
        .animation(.easeInOut(duration: 0.45), value: bgId)
    }

    @ViewBuilder
    private func fallbackScene(_ id: String) -> some View {
        let palette = bgPalette(id)
        ZStack {
            LinearGradient(colors: palette.colors, startPoint: .top, endPoint: .bottom)
            // 窗户光束 / 晚霞氛围层
            Circle()
                .fill(palette.glow.opacity(0.32))
                .frame(width: 620, height: 620)
                .blur(radius: 100)
                .offset(x: -220, y: -160)

            // 场景标签微弱水印（提醒当前场景位置，放入正式背景图后自动消失）
            VStack {
                HStack {
                    Spacer()
                    Text("场景：\(palette.label)")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.white.opacity(0.45))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(.black.opacity(0.2), in: Capsule())
                        .padding(.top, 58)
                        .padding(.trailing, 18)
                }
                Spacer()
            }
        }
    }

    private func bgPalette(_ id: String) -> (colors: [Color], glow: Color, label: String) {
        switch id {
        case "clubroom_day":
            return ([Color(hex: "#3A5A78"), Color(hex: "#6C91A8"), Color(hex: "#D9C3A3")], Color(hex: "#FFF1C1"), "旧图书馆二楼 · 学习部部室（午后）")
        case "clubroom_sunset":
            return ([Color(hex: "#3E2F5B"), Color(hex: "#B55D6D"), Color(hex: "#F2A679")], Color(hex: "#FFD194"), "学习部部室（黄昏）")
        case "classroom_day":
            return ([Color(hex: "#4B86B4"), Color(hex: "#8CC0DE"), Color(hex: "#EAE0D5")], Color(hex: "#FFFFFF"), "星见学园 · 教室（白天）")
        case "classroom_sunset":
            return ([Color(hex: "#432E54"), Color(hex: "#B85C5C"), Color(hex: "#F2B880")], Color(hex: "#FFCC80"), "星见学园 · 教室（黄昏）")
        case "corridor_day":
            return ([Color(hex: "#6BA3BE"), Color(hex: "#A8D0E6"), Color(hex: "#F4EDE2")], Color(hex: "#FFFBE0"), "学园走廊（清晨）")
        case "library_evening":
            return ([Color(hex: "#141E30"), Color(hex: "#243B55"), Color(hex: "#4A3F35")], Color(hex: "#F6D365"), "旧图书馆 · 闭馆暮色")
        case "rooftop_sunset":
            return ([Color(hex: "#2B2D42"), Color(hex: "#C06C84"), Color(hex: "#F8B195")], Color(hex: "#FFE29F"), "学园天台（黄昏）")
        case "rooftop_rain":
            return ([Color(hex: "#0F2027"), Color(hex: "#203A43"), Color(hex: "#2C5364")], Color(hex: "#90E0EF"), "学园天台（雷雨夜）")
        case "student_council_sunset":
            return ([Color(hex: "#4A304D"), Color(hex: "#9E5A63"), Color(hex: "#F3C6A5")], Color(hex: "#FFE6CC"), "学生会室（黄昏）")
        case "sakura_slope_sunset":
            return ([Color(hex: "#453A94"), Color(hex: "#D66D75"), Color(hex: "#F7B7A3")], Color(hex: "#FFD6E0"), "海边樱花坡道（黄昏）")
        case "playground_sunset":
            return ([Color(hex: "#3A2342"), Color(hex: "#C85A32"), Color(hex: "#F5B971")], Color(hex: "#FFE082"), "学园操场（夕阳）")
        case "seaside_station_sunset":
            return ([Color(hex: "#1F2248"), Color(hex: "#6E48AA"), Color(hex: "#E68A7E")], Color(hex: "#FFB3BA"), "海边无人车站（黄昏）")
        case "cafe_afternoon":
            return ([Color(hex: "#5C4033"), Color(hex: "#8D6E63"), Color(hex: "#D7CCC8")], Color(hex: "#FFE8C2"), "街角咖啡馆（午后）")
        case "study_night":
            return ([Color(hex: "#0D1321"), Color(hex: "#1D2D44"), Color(hex: "#3E5C76")], Color(hex: "#FFD166"), "主角书桌（深夜）")
        default:
            return ([Color(hex: "#3A5A78"), Color(hex: "#6C91A8"), Color(hex: "#D9C3A3")], Color(hex: "#FFF1C1"), id)
        }
    }
}

/// 角色立绘视图：优先显示 `assets/pack_default/sprites/<char>/<expr>.png`，
/// 尚未放入正式立绘时渲染精致的 Galgame 角色占位立绘（含身高比例、主题色、属性标签与实时表情状态）。
struct CharacterSpriteView: View {
    @ObservedObject private var artwork = AssetLoader.shared
    let stageChar: StageChar
    let profile: CharacterProfile?
    let baseHeight: CGFloat

    var body: some View {
        let scale = profile?.height_scale ?? 1.0
        let spriteHeight = baseHeight * scale

        Group {
            if let img = artwork.spriteImage(charId: stageChar.char, expr: stageChar.expr) {
                Image(nsImage: img)
                    .resizable()
                    .scaledToFit()
                    .frame(height: spriteHeight)
            } else {
                placeholderStandee(height: spriteHeight)
            }
        }
        .brightness(stageChar.speaking ? 0.0 : -0.09)
        .scaleEffect(stageChar.speaking ? 1.01 : 0.99, anchor: .bottom)
        .offset(y: stageChar.speaking ? -8 : 0)
        .shadow(color: .black.opacity(stageChar.speaking ? 0.22 : 0.1), radius: 10, y: 5)
        .animation(.spring(response: 0.32, dampingFraction: 0.78), value: stageChar.speaking)
        .animation(.easeInOut(duration: 0.2), value: stageChar.expr)
    }

    private func placeholderStandee(height: Double) -> some View {
        let theme = profile?.themeColor ?? Color.pink
        let exprMeta = expressionInfo(stageChar.expr)

        return VStack(spacing: 0) {
            Spacer()
            ZStack(alignment: .bottom) {
                // 柔光轮廓立牌
                RoundedRectangle(cornerRadius: 28)
                    .fill(
                        LinearGradient(
                            colors: [theme.opacity(0.92), theme.opacity(0.58), Color.black.opacity(0.55)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 245, height: min(height * 0.78, 430))
                    .overlay(
                        RoundedRectangle(cornerRadius: 28)
                            .strokeBorder(.white.opacity(stageChar.speaking ? 0.85 : 0.3), lineWidth: stageChar.speaking ? 2.5 : 1)
                    )

                VStack(spacing: 14) {
                    // 表情徽章
                    Text(exprMeta.badge)
                        .playerFont(.caption, weight: .bold)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(.black.opacity(0.42), in: Capsule())
                        .foregroundStyle(.white)

                    // 角色头像圆徽（带表情符 + 角色首字）
                    ZStack {
                        Circle()
                            .fill(.white.opacity(0.22))
                            .frame(width: 112, height: 112)
                        Circle()
                            .strokeBorder(.white.opacity(0.85), lineWidth: 3)
                            .frame(width: 112, height: 112)
                        VStack(spacing: 2) {
                            Text(exprMeta.kaomoji)
                                .playerFont(.title2, weight: .bold)
                                .foregroundStyle(.white)
                            Text(String((profile?.name ?? stageChar.char).prefix(2)))
                                .playerFont(.caption, weight: .semibold)
                                .foregroundStyle(.white.opacity(0.9))
                        }
                    }

                    VStack(spacing: 4) {
                        Text(profile?.name ?? stageChar.char)
                            .playerFont(.title3, weight: .bold)
                            .foregroundStyle(.white)
                        Text(profile?.archetype ?? "")
                            .playerFont(.caption)
                            .foregroundStyle(.white.opacity(0.9))
                        Text(profile?.grade ?? "")
                            .playerFont(.caption2)
                            .foregroundStyle(.white.opacity(0.72))
                    }

                    Spacer().frame(height: 54)
                }
                .padding(.top, 24)
            }
        }
        .frame(height: height)
    }

    private func expressionInfo(_ expr: String) -> (badge: String, kaomoji: String) {
        switch expr {
        case "happy": return ("开心 · happy", "^▽^")
        case "sad": return ("失落 · sad", "；_；")
        case "angry": return ("生气 · angry", ">皿<")
        case "surprised": return ("惊讶 · surprised", "O_O!")
        case "shy": return ("害羞 · shy", "///ω///")
        case "thinking": return ("思考 · thinking", "・_・?")
        case "smug": return ("得意 · smug", "￣ー￣")
        default: return ("通常 · normal", "・‿・")
        }
    }
}
