import SwiftUI

struct RootView: View {
    @Bindable var model: AppModel

    var body: some View {
        Group {
            switch model.mode {
            case .library: LibraryView(library: model.library)
            case .capture: CaptureView(model: model.capture)
            }
        }
        .frame(minWidth: 900, minHeight: 560)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Mode", selection: $model.mode) {
                    Text("Bibliothèque").tag(AppModel.Mode.library)
                    Text("Capture").tag(AppModel.Mode.capture)
                }
                .pickerStyle(.segmented)
            }
        }
        .task { await model.library.refreshIndexIfNeeded() }
        .task { await model.library.watchAnalysis() }
        .task { await model.capture.run() }
    }
}
