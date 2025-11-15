#if os(iOS)
import SwiftUI

struct PhoneRootView: View {
    @StateObject private var viewModel = ThoughtzViewModel()
    @State private var showingNewPatient = false

    var body: some View {
        NavigationStack {
            List {
                ForEach(viewModel.patients) { patient in
                    NavigationLink(value: patient.id) {
                        HStack(spacing: 12) {
                            EmojiAvatar(emoji: patient.emoji, size: 36)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(patient.name)
                                    .font(.headline)
                                Text(summary(for: patient))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .navigationTitle("Thoughtz")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button(action: { presentNewPatientSheet() }) {
                        Image(systemName: "person.badge.plus")
                    }
                }
            }
            .navigationDestination(for: Patient.ID.self) { patientID in
                PhonePatientDetailView(viewModel: viewModel, patientID: patientID)
            }
            .sheet(isPresented: $showingNewPatient) {
                PhoneNewPatientSheet(viewModel: viewModel, isPresented: $showingNewPatient)
                    .presentationDetents([.medium, .large])
            }
        }
    }

    private func presentNewPatientSheet() {
        viewModel.startNewPatient()
        showingNewPatient = true
    }

    private func summary(for patient: Patient) -> String {
        let active = patient.thoughts.filter { !$0.isCompleted }.count
        let completed = patient.thoughts.filter { $0.isCompleted }.count
        if patient.thoughts.isEmpty {
            return "Sin notas todavía"
        } else {
            return "Pendientes: \(active) · Completados: \(completed)"
        }
    }
}

private struct PhonePatientDetailView: View {
    @ObservedObject var viewModel: ThoughtzViewModel
    let patientID: Patient.ID

    var body: some View {
        List {
            Section(header: Text("Timeline")) {
                let timeline = viewModel.timeline(for: patientID)
                if timeline.isEmpty {
                    ContentUnavailableView(
                        "Sin pensamientos",
                        systemImage: "text.badge.plus",
                        description: Text("Agrega notas desde la versión de escritorio o pronto desde aquí.")
                    )
                } else {
                    ForEach(timeline) { thought in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(thought.text)
                                    .font(.body)
                                    .foregroundStyle(thought.isCompleted ? .secondary : .primary)
                                Spacer()
                                if thought.isCompleted {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.green)
                                }
                            }
                            Text(thought.createdAt, style: .date)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
        .navigationTitle(viewModel.patient(with: patientID)?.name ?? "Persona")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct PhoneNewPatientSheet: View {
    @ObservedObject var viewModel: ThoughtzViewModel
    @Binding var isPresented: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section("Nombre") {
                    TextField("Nombre", text: $viewModel.newPatientName)
                }

                Section("Emoji") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(viewModel.emojiSuggestions, id: \.self) { emoji in
                                Button(action: { viewModel.newPatientEmoji = emoji }) {
                                    Text(emoji)
                                        .font(.title2)
                                        .padding(8)
                                        .background(
                                            Circle()
                                                .fill(emoji == viewModel.newPatientEmoji ? Color.accentColor.opacity(0.2) : .clear)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .navigationTitle("Nueva persona")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") {
                        viewModel.cancelNewPatient()
                        isPresented = false
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        if viewModel.saveNewPatient() {
                            isPresented = false
                        }
                    }
                    .disabled(!viewModel.canSaveNewPatient)
                }
            }
        }
    }
}

#Preview("iPhone") {
    PhoneRootView()
}
#endif
