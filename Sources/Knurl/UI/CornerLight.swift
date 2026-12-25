import KnurlCore
import SwiftUI

/// The light on one corner of the trackpad drawing, from the moment it comes on to the moment it is out. The first
/// tap of a double tap arms the corner: a faint light, for as long as the next tap still counts. The tap that fires
/// it sets off a bloom. Every number here is a choice of feel, made on the working trackpad of Knurl's website and
/// taken over from it as it is.
struct CornerLight {
    /// What is drawn at one moment.
    struct Look: Animatable, Equatable {
        /// The light in the corner: how strong it is, and how large next to the size it is drawn at.
        var strength = 0.0, size = 1.0
        /// How strong the flare round the corner's tip is, which only a bloom has.
        var flare = 0.0
        /// The icon's colour: 0 is what it is at rest, 1 the accent, 2 white.
        var icon = 0.0

        var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, Double>> {
            get { .init(.init(strength, size), .init(flare, icon)) }
            set {
                (strength, size) = (newValue.first.first, newValue.first.second)
                (flare, icon) = (newValue.second.first, newValue.second.second)
            }
        }
    }

    /// Whether the corner waits for its next tap. One that has fired, or that waits no longer, does not.
    let isArmed: Bool
    let began = Date.now
    private let course: KeyframeTimeline<Look>

    /// Quick to start and slow to settle.
    private static let ease = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.22, y: 1), endControlPoint: UnitPoint(x: 0.36, y: 1))

    /// Comes on, stays until `seconds` have passed and goes out. `look` is what the corner shows now, which is more
    /// than nothing where the last bloom has not faded yet.
    static func armed(for seconds: Double, from look: Look = Look()) -> CornerLight {
        let on = Look(strength: 0.6)
        return CornerLight(isArmed: true, course: KeyframeTimeline(initialValue: look) {
            KeyframeTrack {
                LinearKeyframe(on, duration: 0.08, timingCurve: ease)
                LinearKeyframe(on, duration: max(0.01, seconds - 0.08)) // one of no length has no value
                LinearKeyframe(Look(), duration: 0.3, timingCurve: ease)
            }
        })
    }

    /// Goes out from whatever the corner shows now.
    static func released(from look: Look) -> CornerLight {
        CornerLight(isArmed: false, course: KeyframeTimeline(initialValue: look) {
            KeyframeTrack { LinearKeyframe(Look(), duration: 0.3, timingCurve: ease) }
        })
    }

    /// Swells past the corner, settles and fades, with the icon white, then in the accent, then as it was.
    /// `calm` is Reduce Motion: the light only fades.
    static func fired(calm: Bool) -> CornerLight {
        CornerLight(isArmed: false, course: KeyframeTimeline(initialValue: calm ? Look(strength: 0.9, icon: 2)
                                                                                : Look(strength: 0.7, size: 0.72, icon: 2)) {
            KeyframeTrack(\.strength) {
                if calm {
                    LinearKeyframe(0.9, duration: 0.45)
                    LinearKeyframe(0, duration: 1.05, timingCurve: ease)
                } else {
                    LinearKeyframe(1, duration: 0.18, timingCurve: ease)
                    LinearKeyframe(0.92, duration: 0.3, timingCurve: ease)
                    LinearKeyframe(0, duration: 1.02, timingCurve: ease)
                }
            }
            KeyframeTrack(\.size) {
                LinearKeyframe(calm ? 1 : 1.1, duration: 0.18, timingCurve: ease)
                LinearKeyframe(1, duration: 0.3, timingCurve: ease)
            }
            KeyframeTrack(\.flare) {
                LinearKeyframe(0.75, duration: 0.18, timingCurve: ease)
                LinearKeyframe(0, duration: 1.32, timingCurve: ease)
            }
            KeyframeTrack(\.icon) {
                LinearKeyframe(2, duration: 0.45)
                LinearKeyframe(1, duration: 0.6, timingCurve: ease)
                LinearKeyframe(1, duration: 0.45)
                LinearKeyframe(0, duration: 0.25, timingCurve: ease)
            }
        })
    }

    /// How long until the corner is as it was.
    var duration: Double { course.duration }

    func look(after seconds: Double) -> Look { course.value(time: max(0, seconds)) }
    func look(at date: Date = .now) -> Look { look(after: date.timeIntervalSince(began)) }
}

/// Draws a corner from moment to moment while it is lit, and otherwise only when something else asks for it.
struct CornerClock<Content: View>: View {
    var light: CornerLight?
    @ViewBuilder var content: (CornerLight.Look) -> Content

    var body: some View {
        TimelineView(.animation(paused: light == nil)) { context in
            content(light?.look(at: context.date) ?? CornerLight.Look())
        }
    }
}

#if DEBUG
extension CornerLight {
    /// The same light held at one moment of its course, for a picture.
    func held(after seconds: Double) -> CornerLight {
        let look = look(after: seconds)
        return CornerLight(isArmed: isArmed, course: KeyframeTimeline(initialValue: look) {
            KeyframeTrack { LinearKeyframe(look, duration: 1) }
        })
    }
}
#endif
