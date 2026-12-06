import SwiftUI

/// Signing in on Uber's site in the in-app browser also signs in the app. Pasting the session cookies is the fallback.
struct SignInView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = SessionStore.shared
    @State private var text = ""
    @State private var failed = false

    var body: some View {
        List {
            Button("Sign in on Uber's site") {
                Browser.open(URL(string: "https://m.uber.com/")!)
                dismiss()
            }
            Text("Or sign in at m.uber.com on a computer, copy the sid and csid cookies, and paste them here as\nsid=…; csid=…")
                .font(.footnote).foregroundStyle(.secondary)
            TextField("sid=…; csid=…", text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Save") {
                failed = !store.signIn(pasted: text)
                if !failed { dismiss() }
            }
            .disabled(text.isEmpty)
            if failed { Text("Couldn't find both sid and csid.").foregroundStyle(.orange) }
            if store.session != nil {
                Button("Sign out", role: .destructive) { store.save(nil) }
            }
        }
        .navigationTitle("Uber sign-in")
    }
}
