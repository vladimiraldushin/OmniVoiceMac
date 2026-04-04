import SwiftUI

struct NonVerbalToolbar: View {
    @Binding var text: String

    private let tags: [(String, String)] = [
        ("laughter", "Laughter"),
        ("sigh", "Sigh"),
        ("sniff", "Sniff"),
        ("surprise-ah", "Surprise"),
        ("question-en", "Question"),
        ("cough", "Cough"),
        ("hmm", "Hmm"),
        ("breath", "Breath"),
    ]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Text("Tags:")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ForEach(tags, id: \.0) { tag, label in
                    Button {
                        insertTag(tag)
                    } label: {
                        Text("[\(label)]")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            .padding(.horizontal)
        }
    }

    private func insertTag(_ tag: String) {
        text += " [\(tag)] "
    }
}
