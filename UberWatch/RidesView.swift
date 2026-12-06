import SwiftUI

struct RidesView: View {
    let pickup: Place
    let dropoff: Place

    @State private var showTrip = false
    @State private var options: [RideOption]?
    @State private var payment = ""
    @State private var error: UberError?
    @State private var chosen: RideOption?
    @State private var busy = false

    var body: some View {
        List {
            if let error {
                Text(error.message).foregroundStyle(.orange)
                if error != .outcomeUnknown { Button("Try again") { Task { await load() } } }
            }
            if let options {
                if options.isEmpty && error == nil { Text("No rides available here.") }
                ForEach(options) { option in
                    Button { chosen = option } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(option.name).lineLimit(1)
                                Text(option.eta).font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(option.fare)
                        }
                    }
                }
            } else if error == nil {
                ProgressView()
            }
        }
        .navigationTitle("Rides")
        .disabled(busy)
        .navigationDestination(isPresented: $showTrip) { StatusView() }
        .task { await load() }
        .confirmationDialog(
            chosen.map { "Request \($0.name) for \($0.fare)?" } ?? "", isPresented: .constant(chosen != nil),
            titleVisibility: .visible, presenting: chosen
        ) { option in
            Button("Request, pay with \(payment)") { Task { await book(option) } }
            Button("Cancel", role: .cancel) { chosen = nil }
        }
    }

    private func load() async {
        error = nil
        options = nil
        let api = UberAPI.shared
        switch await Failures.shared.run({
            (try await api.defaultPayment().methodName, try await api.options(pickup: UberPlace(pickup), dropoff: UberPlace(dropoff)))
        }) {
        case .success(let (name, found)): (payment, options) = (name, found)
        case .failure(let failure): error = failure
        }
    }

    private func book(_ option: RideOption) async {
        chosen = nil
        busy = true
        defer { busy = false }
        switch await Failures.shared.run({
            try await UberAPI.shared.request(option, pickup: UberPlace(pickup), dropoff: UberPlace(dropoff))
        }) {
        case .success(nil):
            showTrip = true
        case .success(let repriced?):
            // The price went up since it was shown: ask again at the new price.
            if let index = options?.firstIndex(where: { $0.id == repriced.id }) { options?[index] = repriced }
            chosen = repriced
        case .failure(let failure):
            error = failure
        }
    }
}
