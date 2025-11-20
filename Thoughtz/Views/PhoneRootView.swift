#if os(iOS)
import SwiftUI
import UIKit

struct PhoneRootView: View {
    @StateObject private var viewModel = ThoughtzViewModel()
    @State private var showingNewPatient = false
    @State private var showingArrangePatients = false
    @State private var path = NavigationPath()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack(path: $path) {
            PhoneThoughtsView(
                viewModel: viewModel,
                presentNewPatient: presentNewPatientSheet,
                presentArrangePatients: presentArrangePatientsSheet,
                openSubthoughts: { thought in
                    viewModel.selectedThoughtID = thought.id
                    path.append(thought.id)
                }
            )
            .navigationDestination(for: Thought.ID.self) { thoughtID in
                PhoneSubthoughtsView(
                    viewModel: viewModel,
                    thoughtID: thoughtID,
                    presentNewPatient: presentNewPatientSheet,
                    presentArrangePatients: presentArrangePatientsSheet
                )
            }
            .sheet(isPresented: $showingNewPatient) {
                PhoneNewPatientSheet(viewModel: viewModel, isPresented: $showingNewPatient)
                    .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showingArrangePatients) {
                PhoneArrangePatientsSheet(viewModel: viewModel, isPresented: $showingArrangePatients)
                    .presentationDetents([.fraction(0.5), .large])
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                viewModel.refreshFromCloud()
            }
        }
        .alert("iCloud", isPresented: syncErrorBinding) {
            Button("OK", role: .cancel) {
                viewModel.syncErrorMessage = nil
            }
        } message: {
            Text(viewModel.syncErrorMessage ?? "")
        }
    }

    private var syncErrorBinding: Binding<Bool> {
        Binding(
            get: { viewModel.syncErrorMessage != nil },
            set: { if !$0 { viewModel.syncErrorMessage = nil } }
        )
    }

    private func presentNewPatientSheet() {
        viewModel.startNewPatient()
        showingNewPatient = true
    }

    private func presentArrangePatientsSheet() {
        guard viewModel.patients.count > 1 else { return }
        showingArrangePatients = true
    }
}

private struct PhoneThoughtsView: View {
    @ObservedObject var viewModel: ThoughtzViewModel
    var presentNewPatient: () -> Void
    var presentArrangePatients: () -> Void
    var openSubthoughts: (Thought) -> Void

    @FocusState private var composerFocused: Bool
    @State private var editingThoughtID: Thought.ID?
    @State private var editingThoughtText = ""

    private var composerDisabled: Bool { viewModel.selectedPatient == nil }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PatientRibbon(
                    viewModel: viewModel,
                    presentNewPatient: presentNewPatient,
                    presentArrangePatients: presentArrangePatients
                )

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
                            handleThoughtDraftChange(newValue)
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
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: focusComposer)
        .onChange(of: viewModel.selectedPatientID) { _, _ in
            focusComposer()
            cancelThoughtEditing()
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
                        if editingThoughtID == thought.id {
                            PhoneThoughtCard(
                                thought: thought,
                                isSelected: thought.id == viewModel.selectedThoughtID,
                                isEditing: true,
                                editingText: editingThoughtText,
                                onEditingTextChange: { editingThoughtText = $0 },
                                toggleCompletion: { viewModel.toggleCompletion(thought) },
                                deleteThought: { viewModel.deleteThought(thought) },
                                beginEditing: { beginEditingThought(thought) },
                                commitEditing: commitThoughtEditing,
                                cancelEditing: cancelThoughtEditing
                            )
                        } else {
                            PhoneThoughtCard(
                                thought: thought,
                                isSelected: thought.id == viewModel.selectedThoughtID,
                                isEditing: false,
                                editingText: editingThoughtText,
                                onEditingTextChange: { editingThoughtText = $0 },
                                toggleCompletion: { viewModel.toggleCompletion(thought) },
                                deleteThought: { viewModel.deleteThought(thought) },
                                beginEditing: { beginEditingThought(thought) },
                                commitEditing: commitThoughtEditing,
                                cancelEditing: cancelThoughtEditing
                            )
                            .onTapGesture {
                                viewModel.selectedThoughtID = thought.id
                                openSubthoughts(thought)
                            }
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
        if let thought = viewModel.postThought() {
            openSubthoughts(thought)
        }
    }

    private func focusComposer() {
        guard !composerDisabled else { return }
        DispatchQueue.main.async {
            composerFocused = true
        }
    }

    private func handleThoughtDraftChange(_ newValue: String) {
        if let newline = newValue.firstIndex(of: "\n") {
            let trimmed = String(newValue[..<newline])
            viewModel.draft = trimmed
            postThought()
            return
        }

        if newValue.count > viewModel.characterLimit {
            viewModel.draft = String(newValue.prefix(viewModel.characterLimit))
        }
    }

    private func beginEditingThought(_ thought: Thought) {
        editingThoughtID = thought.id
        editingThoughtText = thought.text
        composerFocused = false
    }

    private func commitThoughtEditing() {
        guard let editingThoughtID else { return }
        let trimmed = editingThoughtText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        viewModel.updateThought(editingThoughtID, newText: trimmed)
        cancelThoughtEditing()
        focusComposer()
    }

    private func cancelThoughtEditing() {
        editingThoughtID = nil
        editingThoughtText = ""
    }
}

private struct PhoneSubthoughtsView: View {
    @ObservedObject var viewModel: ThoughtzViewModel
    let thoughtID: Thought.ID
    var presentNewPatient: () -> Void
    var presentArrangePatients: () -> Void

    @FocusState private var composerFocused: Bool
    @State private var editingSubthoughtID: Subthought.ID?
    @State private var editingSubthoughtText = ""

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
                PatientRibbon(
                    viewModel: viewModel,
                    presentNewPatient: presentNewPatient,
                    presentArrangePatients: presentArrangePatients
                )

                VStack(alignment: .leading, spacing: 8) {
                    Button(action: cycleComposerKind) {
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
                            handleSubthoughtDraftChange(newValue)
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
            cancelSubthoughtEditing()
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
                                        deleteSubthought: { viewModel.deleteSubthought(subthought, in: thought) },
                                        isEditing: editingSubthoughtID == subthought.id,
                                        editingText: editingSubthoughtText,
                                        onEditingTextChange: { editingSubthoughtText = $0 },
                                        beginEditing: { beginEditingSubthought(subthought) },
                                        commitEditing: commitSubthoughtEditing,
                                        cancelEditing: cancelSubthoughtEditing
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

    private func cycleComposerKind() {
        guard let currentIndex = ThoughtKind.allCases.firstIndex(of: viewModel.subthoughtComposerKind) else { return }
        let nextIndex = (currentIndex + 1) % ThoughtKind.allCases.count
        viewModel.subthoughtComposerKind = ThoughtKind.allCases[nextIndex]
    }

    private func handleSubthoughtDraftChange(_ newValue: String) {
        if let newline = newValue.firstIndex(of: "\n") {
            let trimmed = String(newValue[..<newline])
            viewModel.subthoughtDraft = trimmed
            postSubthought()
            return
        }

        viewModel.handleNumericShortcutIfNeeded(newValue)
    }

    private func beginEditingSubthought(_ subthought: Subthought) {
        editingSubthoughtID = subthought.id
        editingSubthoughtText = subthought.text
        composerFocused = false
    }

    private func commitSubthoughtEditing() {
        guard let editingSubthoughtID else { return }
        let trimmed = editingSubthoughtText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        viewModel.updateSubthought(editingSubthoughtID, in: thoughtID, newText: trimmed)
        cancelSubthoughtEditing()
        focusComposer()
    }

    private func cancelSubthoughtEditing() {
        editingSubthoughtID = nil
        editingSubthoughtText = ""
    }
}

private struct PatientRibbon: View {
    @ObservedObject var viewModel: ThoughtzViewModel
    var presentNewPatient: () -> Void
    var presentArrangePatients: () -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                Button(action: presentNewPatient) {
                    AddPatientCircle()
                }
                .buttonStyle(.plain)

                Button(action: presentArrangePatients) {
                    ArrangePatientsControl()
                }
                .buttonStyle(.plain)
                .disabled(viewModel.patients.count < 2)
                .opacity(viewModel.patients.count < 2 ? 0.35 : 1)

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

private struct PhoneArrangePatientsSheet: View {
    @ObservedObject var viewModel: ThoughtzViewModel
    @Binding var isPresented: Bool
    @State private var arrangedPatients: [Patient]

    init(viewModel: ThoughtzViewModel, isPresented: Binding<Bool>) {
        self.viewModel = viewModel
        _isPresented = isPresented
        _arrangedPatients = State(initialValue: viewModel.patients)
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(arrangedPatients) { patient in
                    HStack(spacing: 12) {
                        Circle()
                            .fill(Color(uiColor: .secondarySystemBackground))
                            .overlay(
                                Circle()
                                    .stroke(Color.secondary.opacity(0.3), lineWidth: 1)
                            )
                            .frame(width: 36, height: 36)
                            .overlay {
                                Text(patient.emoji.isEmpty ? "🙂" : patient.emoji)
                                    .font(.title3)
                            }
                        Text(patient.name)
                        Spacer()
                        Image(systemName: "line.3.horizontal")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
                .onMove(perform: movePatients)
            }
            .listStyle(.insetGrouped)
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Arrange People")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { isPresented = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { saveArrangement() }
                        .disabled(arrangedPatients.count < 2)
                }
            }
        }
        .onAppear {
            arrangedPatients = viewModel.patients
        }
        .onChange(of: viewModel.patients) { _, newValue in
            arrangedPatients = newValue
        }
    }

    private func movePatients(from source: IndexSet, to destination: Int) {
        arrangedPatients.move(fromOffsets: source, toOffset: destination)
    }

    private func saveArrangement() {
        guard arrangedPatients.count > 1 else {
            isPresented = false
            return
        }
        viewModel.reorderPatients(arrangedPatients)
        isPresented = false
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

private struct ArrangePatientsControl: View {
    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(uiColor: .secondarySystemBackground))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color.secondary.opacity(0.3), lineWidth: 1)
                    )
                    .frame(width: 56, height: 56)
                Image(systemName: "arrow.up.arrow.down")
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }
            Text("Arrange")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .frame(width: 60)
        }
    }
}

private struct PhoneThoughtCard: View {
    let thought: Thought
    let isSelected: Bool
    var isEditing: Bool
    var editingText: String
    var onEditingTextChange: (String) -> Void
    var toggleCompletion: () -> Void
    var deleteThought: () -> Void
    var beginEditing: () -> Void
    var commitEditing: () -> Void
    var cancelEditing: () -> Void

    var body: some View {
        let editingBinding = Binding(
            get: { editingText },
            set: { onEditingTextChange($0) }
        )

        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                Button(action: toggleCompletion) {
                    Image(systemName: thought.isCompleted ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(thought.isCompleted ? Color.green : ThoughtKind.trigger.tintColor)
                        .font(.title3)
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 6) {
                    if isEditing {
                        SelectableTextView(
                            text: editingBinding,
                            isFirstResponder: isEditing,
                            onCommit: commitEditing
                        )
                        .frame(minHeight: 36)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color(uiColor: .secondarySystemBackground)))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(Color.accentColor.opacity(0.6), lineWidth: 1)
                        )
                    } else {
                        Text(thought.text)
                            .font(.body)
                            .foregroundStyle(thought.isCompleted ? .secondary : .primary)
                            .strikethrough(thought.isCompleted)
                    }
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
                if isEditing {
                    Button("Cancelar", action: cancelEditing)
                        .font(.caption)
                    Button("Guardar", action: commitEditing)
                        .font(.caption)
                } else {
                    Button(action: beginEditing) {
                        Label("Editar", systemImage: "pencil")
                            .font(.caption)
                    }
                    Button(role: .destructive, action: deleteThought) {
                        Label("Borrar", systemImage: "trash")
                            .font(.caption)
                    }
                }
            }
            .buttonStyle(.borderless)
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
    var isEditing: Bool
    var editingText: String
    var onEditingTextChange: (String) -> Void
    var beginEditing: () -> Void
    var commitEditing: () -> Void
    var cancelEditing: () -> Void

    var body: some View {
        let editingBinding = Binding(
            get: { editingText },
            set: { onEditingTextChange($0) }
        )

        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                Button(action: toggleCompletion) {
                    Image(systemName: subthought.isCompleted ? "checkmark.square.fill" : "square")
                        .foregroundStyle(subthought.isCompleted ? Color.green : subthought.kind.tintColor)
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 4) {
                    if isEditing {
                        SelectableTextView(
                            text: editingBinding,
                            isFirstResponder: isEditing,
                            onCommit: commitEditing
                        )
                        .frame(minHeight: 36)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color(uiColor: .secondarySystemBackground)))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(Color.accentColor.opacity(0.6), lineWidth: 1)
                        )
                    } else {
                        Text(subthought.text)
                            .font(.subheadline)
                            .foregroundStyle(subthought.isCompleted ? .secondary : .primary)
                            .strikethrough(subthought.isCompleted)
                    }
                    Text(subthought.createdAt, style: .time)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 18) {
                if isEditing {
                    Button("Cancelar", action: cancelEditing)
                        .font(.caption)
                    Button("Guardar", action: commitEditing)
                        .font(.caption)
                } else {
                    Button(action: beginEditing) {
                        Label("Editar", systemImage: "pencil")
                            .font(.caption)
                    }
                    Button(role: .destructive, action: deleteSubthought) {
                        Label("Borrar", systemImage: "trash")
                            .font(.caption)
                    }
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

private struct SelectableTextView: UIViewRepresentable {
    @Binding var text: String
    var isFirstResponder: Bool
    var onCommit: () -> Void

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.delegate = context.coordinator
        textView.isScrollEnabled = false
        textView.backgroundColor = .clear
        textView.font = UIFont.preferredFont(forTextStyle: .body)
        textView.returnKeyType = .done
        textView.textContainerInset = .zero
        textView.textContainer.lineFragmentPadding = 0
        textView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return textView
    }

    func updateUIView(_ uiView: UITextView, context: Context) {
        if uiView.text != text {
            uiView.text = text
        }

        if isFirstResponder {
            if !uiView.isFirstResponder {
                uiView.becomeFirstResponder()
                DispatchQueue.main.async {
                    uiView.selectedRange = NSRange(location: 0, length: uiView.text.count)
                }
            }
        } else if uiView.isFirstResponder {
            uiView.resignFirstResponder()
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        private var parent: SelectableTextView

        init(parent: SelectableTextView) {
            self.parent = parent
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            DispatchQueue.main.async {
                textView.selectedRange = NSRange(location: 0, length: textView.text.count)
            }
        }

        func textViewDidChange(_ textView: UITextView) {
            parent.text = textView.text ?? ""
        }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            if text == "\n" {
                parent.onCommit()
                return false
            }
            return true
        }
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
