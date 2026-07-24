import SwiftUI

enum AppTheme {
    static let forest = Color(red: 0.027, green: 0.239, blue: 0.208)
    static let forestDeep = Color(red: 0.012, green: 0.176, blue: 0.157)
    static let bone = Color(red: 0.969, green: 0.965, blue: 0.945)
    static let paper = Color(red: 1.0, green: 0.996, blue: 0.980)
    static let ink = Color(red: 0.078, green: 0.125, blue: 0.114)
    static let muted = Color(red: 0.408, green: 0.451, blue: 0.435)
    static let line = Color(red: 0.851, green: 0.867, blue: 0.847)
    static let teal = Color(red: 0.055, green: 0.482, blue: 0.388)
    static let green = Color(red: 0.043, green: 0.604, blue: 0.424)
    static let red = Color(red: 0.851, green: 0.310, blue: 0.278)
    static let copper = Color(red: 0.702, green: 0.420, blue: 0.239)
    static let amber = Color(red: 0.843, green: 0.580, blue: 0.180)
}

struct StockWatcherCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .background(AppTheme.paper)
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(AppTheme.line, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 18))
    }
}

extension View {
    func stockWatcherCard() -> some View { modifier(StockWatcherCardModifier()) }
}
