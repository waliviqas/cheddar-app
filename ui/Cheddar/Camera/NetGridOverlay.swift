import CVPipeline
import SwiftUI

/*
This view's only job is: draw the net's outline in gold and its 3 × 3 grid in thin white lines over the camera picture.
The outline hugs a rounded net's top corners and the grid squares are cut to fit. The lines follow the net's perspective,
so the squares on the far side of the net look smaller, like the real net does.
*/
struct NetGridOverlay: View {
    let outline: NetOutline  // in screen points

    var body: some View {
        ZStack {
            Path { path in
                for square in outline.squares where square.count > 2 {
                    path.addLines(square.map(point))
                    path.closeSubpath()
                }
            }
            .stroke(.white.opacity(0.9), lineWidth: 1)
            Path { path in
                path.addLines(outline.points.map(point))
                path.closeSubpath()
            }
            .stroke(Theme.cheddar, style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
        }
    }

    private func point(_ spot: Vec2) -> CGPoint {
        CGPoint(x: spot.x, y: spot.y)
    }
}
