import SwiftUI

struct StatusView: View {
    @State private var trip: ActiveTrip?
    @State private var loaded = false
    @State private var error: UberError?
    @State private var confirmCancel = false

    var body: some View {
        List {
            if let error { Text(error.message).foregroundStyle(.orange) }
            if let trip {
                VStack(alignment: .leading) {
                    Text(trip.title.isEmpty ? trip.status : trip.title).font(.headline)
                    if !trip.subtitle.isEmpty { Text(trip.subtitle).font(.footnote).foregroundStyle(.secondary) }
                }
                if !trip.eta.isEmpty { row("ETA", trip.eta) }
                if !trip.driver.isEmpty { row("Driver", trip.driver) }
                if !trip.vehicle.isEmpty { row("Car", trip.vehicle) }
                if !trip.plate.isEmpty { row("Plate", trip.plate) }
                if !trip.pin.isEmpty { row("PIN", trip.pin) }
                if !trip.fare.isEmpty { row("Fare", trip.fare) }
                if trip.cancelable {
                    Button("Cancel ride", role: .destructive) { confirmCancel = true }
                }
            } else if loaded {
                Text("No active ride.")
            } else if error == nil {
                ProgressView()
            }
            Button("Refresh") { Task { await refresh() } }
        }
        .navigationTitle("Trip")
        .task {
            while !Task.isCancelled {
                await refresh()
                try? await Task.sleep(nanoseconds: 10_000_000_000)
            }
        }
        .confirmationDialog("Cancel this ride? Uber may charge a fee.", isPresented: $confirmCancel, titleVisibility: .visible) {
            Button("Cancel ride", role: .destructive) { Task { await cancel() } }
            Button("Keep ride", role: .cancel) {}
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value).lineLimit(1)
        }
    }

    private func refresh() async {
        switch await Failures.shared.run({ try await UberAPI.shared.activeTrip() }) {
        case .success(let found): (trip, loaded, error) = (found, true, nil)
        case .failure(let failure): error = failure
        }
    }

    private func cancel() async {
        guard let trip else { return }
        if case .failure(let failure) = await Failures.shared.run({ try await UberAPI.shared.cancel(trip) }) {
            error = failure
        }
        await refresh()
    }
}
