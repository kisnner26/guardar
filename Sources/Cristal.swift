import SwiftUI

extension Color {
    static let hielo = Color(red: 0.47, green: 0.8, blue: 1)
}

extension View {
    func cristal(_ radio: CGFloat = 26, activo: Bool = false) -> some View {
        modifier(Cristal(radio: radio, activo: activo))
    }
}

private struct Cristal: ViewModifier {
    let radio: CGFloat
    let activo: Bool
    @Environment(\.accessibilityReduceTransparency) private var opaco

    func body(content: Content) -> some View {
        let forma = RoundedRectangle(cornerRadius: radio, style: .continuous)
        let color = activo ? Color.blue.opacity(0.52) : Color.black.opacity(0.24)
        Group {
            if opaco {
                content.background(activo ? Color.blue : Color(white: 0.13), in: forma)
            } else if #available(iOS 26, *) {
                content.glassEffect(.regular.tint(color), in: forma)
            } else {
                content.background(color, in: forma).background(.ultraThinMaterial, in: forma)
            }
        }
        .overlay {
            forma.strokeBorder(LinearGradient(colors: [.white.opacity(0.42), .white.opacity(0.06), .white.opacity(0.21)],
                                              startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8)
                .allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(0.17), radius: 12, y: 7)
    }
}

struct Paisaje: View {
    @AppStorage("paisaje") private var estilo = 0

    var body: some View {
        ZStack {
            LinearGradient(colors: [.black, Color(red: 0.08, green: 0.16, blue: 0.29),
                                    Color(red: 0.32, green: 0.47, blue: 0.61),
                                    estilo == 1 ? Color.hielo : Color(red: 0.96, green: 0.65, blue: 0.47), .black],
                           startPoint: .top, endPoint: UnitPoint(x: 0.38, y: 0.59))
            Canvas { context, size in
                let w = size.width, h = size.height
                for i in 1...160 {
                    let x = CGFloat(i * 937 % 997) / 997 * w
                    let y = CGFloat(i * i * 139 % 991) / 991 * h * 0.34
                    let d = CGFloat(i % 4 + 1) * 0.42
                    context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: d, height: d)), with: .color(.white.opacity(0.58)))
                }
                let luna = CGPoint(x: w * 0.74, y: h * 0.24)
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
                    Gradient(colors: [.white.opacity(0.43), .clear]), center: luna, startRadius: 4, endRadius: 120))
                context.fill(Path(ellipseIn: CGRect(x: luna.x - 16, y: luna.y - 16, width: 32, height: 32)), with: .color(.white.opacity(0.9)))
                for capa in 0..<8 {
                    let k = CGFloat(capa)
                    var p = Path()
                    p.move(to: CGPoint(x: 0, y: h))
                    for x in stride(from: CGFloat.zero, through: w + 1, by: 1) {
                        let t = x / w * 5 + k * 3.7
                        var y = 0.39 + k * 0.061 + 0.065 * sin(t)
                        for j in 1...7 {
                            let f = pow(2.0, CGFloat(j))
                            y += 0.042 * sin(t * f + k + sin(t * 3)) / f
                        }
                        p.addLine(to: CGPoint(x: x, y: y * h))
                    }
                    p.addLine(to: CGPoint(x: w, y: h))
                    p.closeSubpath()
                    let luz = 0.38 - Double(capa) * 0.043
                    let cima = Color(red: luz * 0.72, green: luz, blue: luz * 1.42)
                    context.fill(p, with: .linearGradient(Gradient(colors: [cima, .black]),
                        startPoint: CGPoint(x: 0, y: h * (0.34 + k * 0.061)), endPoint: CGPoint(x: 0, y: h)))
                }
            }
            LinearGradient(colors: [.black.opacity(0.15), .clear, .black.opacity(0.38)], startPoint: .top, endPoint: .bottom)
            if estilo == 2 { Color(white: 0.035) }
        }.ignoresSafeArea().accessibilityHidden(true)
    }
}
