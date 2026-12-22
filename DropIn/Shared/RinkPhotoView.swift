import RinkData
import SwiftUI

struct RinkPhotoView: View {
    let rink: Rink
    @State private var image: UIImage?
    @State private var isMissing = false

    var body: some View {
        Color.card
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .transition(.opacity)
                } else if isMissing || rink.photo == nil {
                    RinkMark()
                        .stroke(Color.general, lineWidth: 2)
                        .aspectRatio(1.9, contentMode: .fit)
                        .padding(12)
                        .frame(maxWidth: 220)
                }
            }
            .clipped()
            .accessibilityHidden(true)
            .task(id: rink.id) {
                image = nil
                isMissing = false
                let loaded = await PhotoLibrary.shared.photo(for: rink)
                withAnimation(.easeOut(duration: 0.2)) {
                    image = loaded
                    isMissing = loaded == nil
                }
            }
    }
}

nonisolated struct RinkMark: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path(roundedRect: rect, cornerRadius: rect.height * 0.32)
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        let radius = rect.height * 0.18
        path.move(to: CGPoint(x: rect.midX + radius, y: rect.midY))
        path.addEllipse(in: CGRect(
            x: rect.midX - radius, y: rect.midY - radius, width: radius * 2, height: radius * 2
        ))
        return path
    }
}
