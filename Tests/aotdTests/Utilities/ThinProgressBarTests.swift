import Testing
import UIKit
@testable import aotd

@MainActor
struct ThinProgressBarTests {
    private func fill(_ progress: CGFloat, mirrored: Bool = false) -> CGRect {
        let bar = ThinProgressBar(track: .gray)
        bar.semanticContentAttribute = mirrored ? .forceRightToLeft : .forceLeftToRight
        bar.frame = CGRect(x: 0, y: 0, width: 200, height: 6)
        bar.progress = progress
        bar.layoutIfNeeded()
        return bar.subviews[0].frame
    }

    @Test func fillsItsShareFromTheLeadingEdge() {
        #expect(fill(0.25) == CGRect(x: 0, y: 0, width: 50, height: 6))
        #expect(fill(0.25, mirrored: true) == CGRect(x: 150, y: 0, width: 50, height: 6))
    }

    @Test func staysWithinItsTrack() {
        #expect(fill(1.4).width == 200)
        #expect(fill(-1).width == 0)
    }
}
