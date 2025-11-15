#if os(iOS)
import SwiftUI

struct PhoneRootView: View {
    @StateObject private var viewModel = ThoughtzViewModel()
    @State private var showingNewPatient = false
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            PhoneThoughtsView(
                viewModel: viewModel,
                presentNewPatient: presentNewPatientSheet,
                openSubthoughts: { thought in
                    viewModel.selectedThoughtID = thought.id
                    path.append(thought.id)
                }
            )
            .navigationDestination(for: Thought.ID.self) { thoughtID in
                PhoneSubthoughtsView(
                    viewModel: viewModel,
                    thoughtID: thoughtID,
                    presentNewPatient: presentNewPatientSheet
                )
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
}

private struct PhoneThoughtsView: View {
    @ObservedObject var viewModel: ThoughtzViewModel
    var presentNewPatient: () -> Void
    var openSubthoughts: (Thought) -> Void

    @FocusState private var composerFocused: Bool

    private var composerDisabled: Bool { viewModel.selectedPatient == nil }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PatientRibbon(viewModel: viewModel, presentNewPatient: presentNewPatient)

                VStack(alignment: .leading, spacing: 8) {
                    TextField("Escribe un thought", text: $viewModel.draft, axis: .vertical)
                        .textFieldStyle(.plain)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 14)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color(uiColor: .secondarySystemBackground)))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14)
                                .stroke(ThoughtKind.trigger.tintColor.opacity(composerDisabled ? 0.4 : 1), lineWidth: 1.7)
                        )
                        .submitLabel(.done)
                        .focused($composerFocused)
                        .disabled(composerDisabled)
                        .opacity(composerDisabled ? 0.4 : 1)
                        .onSubmit(postThought)
                        .onChange(of: viewModel.draft) { _, newValue in
                            guard newValue.count <= viewModel.characterLimit else {
                                viewModel.draft = String(newValue.prefix(viewModel.characterLimit))
                                return
                            }
                        }
                    if viewModel.isAtCharacterLimit {
                        Text("Límite de \(viewModel.characterLimit) caracteres alcanzado")
                            .font(.caption2)
                            .foregroundStyle(.red)
                    }
                }

                thoughtsTimeline
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
        .navigationTitle("Thoughts")
        .toolbarTitleDisplayMode(.large)
        .onAppear(perform: focusComposer)
        .onChange(of: viewModel.selectedPatientID) { _, _ in
            focusComposer()
        }
    }

    @ViewBuilder
    private var thoughtsTimeline: some View {
        if let patient = viewModel.selectedPatient {
            if viewModel.sortedTimeline.isEmpty {
                ContentUnavailableView(
                    "Sin pensamientos",
                    systemImage: "text.badge.plus",
                    description: Text("Empieza a escribir para \(patient.name).").font(.callout)
                )
                .frame(maxWidth: .infinity)
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(viewModel.sortedTimeline) { thought in
                        PhoneThoughtCard(
                            thought: thought,
                            isSelected: thought.id == viewModel.selectedThoughtID,
                            toggleCompletion: { viewModel.toggleCompletion(thought) },
                            deleteThought: { viewModel.deleteThought(thought) }
                        )
                        .onTapGesture {
                            viewModel.selectedThoughtID = thought.id
                            openSubthoughts(thought)
                        }
                    }
                }
            }
        } else if viewModel.patients.isEmpty {
            ContentUnavailableView(
                "Sin personas",
                systemImage: "person.crop.circle.badge.plus",
                description: Text("Agrega a tu primer paciente para empezar.")
            )
            .frame(maxWidth: .infinity)
        } else {
            ContentUnavailableView(
                "Selecciona una persona",
                systemImage: "person.2",
                description: Text("Elige a alguien en la fila superior para ver sus pensamientos.")
            )
            .frame(maxWidth: .infinity)
        }
    }

    private func postThought() {
        if viewModel.postThought() {
            focusComposer()
        }
    }

    private func focusComposer() {
        guard !composerDisabled else { return }
        DispatchQueue.main.async {
            composerFocused = true
        }
    }
}

private struct PhoneSubthoughtsView: View {
    @ObservedObject var viewModel: ThoughtzViewModel
    let thoughtID: Thought.ID
    var presentNewPatient: () -> Void

    @FocusState private var composerFocused: Bool

    private var thought: Thought? {
        if viewModel.selectedThought?.id == thoughtID {
            return viewModel.selectedThought
        }
        guard let patient = viewModel.selectedPatient else { return nil }
        return patient.thoughts.first { $0.id == thoughtID }
    }

    private var composerDisabled: Bool { thought == nil }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PatientRibbon(viewModel: viewModel, presentNewPatient: presentNewPatient)

                VStack(alignment: .leading, spacing: 8) {
                    Menu {
                        ForEach(ThoughtKind.allCases, id: \.self) { kind in
                            Button(action: { viewModel.subthoughtComposerKind = kind }) {
                                Label(kind.displayName, systemImage: kindMenuIcon(kind))
                            }
                        }
                    } label: {
                        ThoughtKindChip(kind: viewModel.subthoughtComposerKind)
                    }
                    .disabled(composerDisabled)

                    TextField("Escribe un subthought", text: $viewModel.subthoughtDraft, axis: .vertical)
                        .textFieldStyle(.plain)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 14)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color(uiColor: .secondarySystemBackground)))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14)
                                .stroke(viewModel.subthoughtComposerKind.tintColor.opacity(composerDisabled ? 0.4 : 1), lineWidth: 1.7)
                        )
                        .disabled(composerDisabled)
                        .opacity(composerDisabled ? 0.4 : 1)
                        .submitLabel(.done)
                        .focused($composerFocused)
                        .onSubmit(postSubthought)
                        .onChange(of: viewModel.subthoughtDraft) { _, newValue in
                            viewModel.handleNumericShortcutIfNeeded(newValue)
                        }
                }

                subthoughtSections
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
        .navigationTitle("Subthoughts")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            viewModel.selectedThoughtID = thoughtID
            focusComposer()
        }
        .onChange(of: viewModel.selectedThoughtID) { _, _ in
            focusComposer()
        }
    }

    @ViewBuilder
    private var subthoughtSections: some View {
        if let thought {
            let sections = viewModel.subthoughtSections(for: thought)
            if sections.isEmpty {
                ContentUnavailableView(
                    "Sin subthoughts",
                    systemImage: "square.and.pencil",
                    description: Text("Empieza a detallar las ideas de este thought.")
                )
                .frame(maxWidth: .infinity)
            } else {
                LazyVStack(spacing: 18) {
                    ForEach(sections.indices, id: \.self) { index in
                        let section = sections[index]
                        VStack(alignment: .leading, spacing: 10) {
                            Text(section.kind.sectionTitle)
                                .font(.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(.secondary)

                            VStack(spacing: 10) {
                                ForEach(section.subthoughts) { subthought in
                                    PhoneSubthoughtCard(
                                        subthought: subthought,
                                        toggleCompletion: { viewModel.toggleSubthought(subthought, in: thought) },
                                        deleteSubthought: { viewModel.deleteSubthought(subthought, in: thought) }
                                    )
                                }
                            }
                        }
                    }
                }
            }
        } else {
            ContentUnavailableView(
                "Sin thought seleccionado",
                systemImage: "questionmark.circle",
                description: Text("Regresa y elige un thought para ver sus detalles.")
            )
            .frame(maxWidth: .infinity)
        }
    }

    private func postSubthought() {
        if viewModel.postSubthought() {
            focusComposer()
        }
    }

    private func focusComposer() {
        guard !composerDisabled else { return }
        DispatchQueue.main.async {
            composerFocused = true
        }
    }

    private func kindMenuIcon(_ kind: ThoughtKind) -> String {
        switch kind {
        case .trigger:
            return "flame"
        case .insight:
            return "sparkles"
        case .prompt:
            return "bolt"
        }
    }
}

private struct PatientRibbon: View {
    @ObservedObject var viewModel: ThoughtzViewModel
    var presentNewPatient: () -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                Button(action: presentNewPatient) {
                    AddPatientCircle()
                }
                .buttonStyle(.plain)

                ForEach(viewModel.patients) { patient in
                    Button(action: { viewModel.selectPatient(patient) }) {
                        PatientCircleButton(
                            patient: patient,
                            isSelected: patient.id == viewModel.selectedPatientID
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 4)
        }
    }
}

private struct PatientCircleButton: View {
    let patient: Patient
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 6) {
            Circle()
                .fill(isSelected ? Color.accentColor.opacity(0.2) : Color(uiColor: .secondarySystemBackground))
                .overlay(
                    Circle()
                        .stroke(isSelected ? Color.accentColor : Color.secondary.opacity(0.3), lineWidth: isSelected ? 2 : 1)
                )
                .frame(width: 56, height: 56)
                .overlay {
                    Text(patient.emoji.isEmpty ? "🙂" : patient.emoji)
                        .font(.system(size: 24))
                }
            Text(patient.name)
                .font(.caption2)
                .foregroundStyle(isSelected ? .primary : .secondary)
                .lineLimit(1)
                .frame(width: 60)
        }
    }
}

private struct AddPatientCircle: View {
    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(Color(uiColor: .secondarySystemBackground))
                    .overlay(Circle().stroke(Color.secondary.opacity(0.3), lineWidth: 1))
                    .frame(width: 56, height: 56)
                Image(systemName: "plus")
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }
            Text("Nuevo")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .frame(width: 60)
        }
    }
}

private struct PhoneThoughtCard: View {
    let thought: Thought
    let isSelected: Bool
    var toggleCompletion: () -> Void
    var deleteThought: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                Button(action: toggleCompletion) {
                    Image(systemName: thought.isCompleted ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(thought.isCompleted ? Color.green : ThoughtKind.trigger.tintColor)
                        .font(.title3)
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 6) {
                    Text(thought.text)
                        .font(.body)
                        .foregroundStyle(thought.isCompleted ? .secondary : .primary)
                        .strikethrough(thought.isCompleted)
                    HStack(spacing: 8) {
                        Text(thought.createdAt, style: .time)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        if thought.isCompleted {
                            Text("Listo")
                                .font(.caption2)
                                .foregroundStyle(.green)
                        }
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 18) {
                Button(role: .destructive, action: deleteThought) {
                    Label("Borrar", systemImage: "trash")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
            }
            .padding(.leading, 40)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(isSelected ? Color.accentColor.opacity(0.12) : Color(uiColor: .systemBackground))
                .shadow(color: Color.black.opacity(0.05), radius: 4, y: 2)
        )
    }
}

private struct PhoneSubthoughtCard: View {
    let subthought: Subthought
    var toggleCompletion: () -> Void
    var deleteSubthought: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                Button(action: toggleCompletion) {
                    Image(systemName: subthought.isCompleted ? "checkmark.square.fill" : "square")
                        .foregroundStyle(subthought.isCompleted ? Color.green : subthought.kind.tintColor)
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        ThoughtKindChip(kind: subthought.kind)
                        Spacer()
                    }
                    Text(subthought.text)
                        .font(.subheadline)
                        .foregroundStyle(subthought.isCompleted ? .secondary : .primary)
                        .strikethrough(subthought.isCompleted)
                    Text(subthought.createdAt, style: .time)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 18) {
                Button(role: .destructive, action: deleteSubthought) {
                    Label("Borrar", systemImage: "trash")
                        .font(.caption)
                }
            }
            .buttonStyle(.borderless)
            .padding(.leading, 40)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color(uiColor: .secondarySystemBackground))
        )
    }
}

private struct ThoughtKindChip: View {
    let kind: ThoughtKind

    var body: some View {
        HStack(spacing: 6) {
            Text(kind.emoji)
            Text(kind.displayName)
                .font(.caption2)
                .fontWeight(.semibold)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(kind.tintColor.opacity(0.15))
        .foregroundStyle(kind.tintColor)
        .clipShape(Capsule())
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
