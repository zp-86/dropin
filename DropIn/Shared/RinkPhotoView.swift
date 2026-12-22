import RinkData
import SwiftUI

struct RinkPhotoView: View {
    let rink: Rink
    @State private var image: UIImage?

    var body: some View {
        Color.card
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .transition(.opacity)
                }
            }
            .clipped()
            .accessibilityHidden(true)
            .task(id: rink.id) {
                image = nil
                let loaded = await PhotoLibrary.shared.photo(for: rink)
                withAnimation(.easeOut(duration: 0.2)) { image = loaded }
            }
    }
}
