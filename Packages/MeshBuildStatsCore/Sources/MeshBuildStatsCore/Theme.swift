import SwiftUI

/// Zustandsfarben, gemeinsam für App und Widgets (SPEC §3).
extension Indicator {
    public var color: Color {
        switch self {
        case .unknown: .secondary
        case .free: .green
        case .attention: .orange
        case .running: .blue
        case .failed: .red
        }
    }
}
