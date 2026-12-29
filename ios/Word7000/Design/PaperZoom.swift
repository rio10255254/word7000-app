import SwiftUI

// The paper that was touched grows into the page it opens, and the page
// shrinks back onto it: where one came from is never in doubt.

/// The paper last touched to open a practice.
@MainActor
enum ZoomOrigin {
    static var current: String?
}

private struct ZoomSpaceKey: EnvironmentKey {
    static let defaultValue: Namespace.ID? = nil
}

extension EnvironmentValues {
    /// Where the papers and the pages they open find each other.
    var zoomSpace: Namespace.ID? {
        get { self[ZoomSpaceKey.self] }
        set { self[ZoomSpaceKey.self] = newValue }
    }
}

/// A paper that a page can grow out of. Not on iOS 18, which cuts the paper to
/// its frame: the shadow shows square corners and the tape loses its top.
private struct ZoomSource: ViewModifier {
    @Environment(\.zoomSpace) private var space
    var id: String

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *), let space {
            content.matchedTransitionSource(id: id, in: space)
        } else {
            content
        }
    }
}

/// A page growing out of the paper touched. With Reduce Motion, before
/// iOS 26, or when no paper was touched, it comes in the usual way.
private struct ZoomsFrom: ViewModifier {
    var space: Namespace.ID?
    var id: String?

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *), let space, let id {
            content.navigationTransition(.zoom(sourceID: id, in: space))
        } else {
            content
        }
    }
}

extension View {
    func zoomSource(_ id: String) -> some View { modifier(ZoomSource(id: id)) }
    func zooms(from id: String?, in space: Namespace.ID?) -> some View { modifier(ZoomsFrom(space: space, id: id)) }
}

/// A practice on the whole screen, grown from the paper that opened it. A
/// swipe down never closes it: a round is left with its own ✕.
struct ZoomedCover<Content: View>: View {
    var space: Namespace.ID
    @ViewBuilder var content: () -> Content
    /// Settled as it opens: changing it later would start the round over.
    @State private var origin: String? = UIAccessibility.isReduceMotionEnabled ? nil : ZoomOrigin.current

    var body: some View {
        content()
            .zooms(from: origin, in: space)
            .interactiveDismissDisabled()
    }
}
