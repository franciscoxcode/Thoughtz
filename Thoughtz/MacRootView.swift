// The entire view is macOS-only, so hide it on iOS builds.
#if os(macOS)

import SwiftUI
import UniformTypeIdentifiers
import AppKit

private let composerFieldBackground = Color(nsColor: .textBackgroundColor)
private let sheetBackground = Color(nsColor: .windowBackgroundColor)

struct MacRootView: View {
    @StateObject private var viewModel = ThoughtzViewModel()
    @State private var draggingThought: Thought?
    @State private var draggingSubthought: Subthought?
    @State private var draggingSubthoughtParentID: Thought.ID?
    @State private var editingThoughtID: Thought.ID?
    @State private var editingThoughtText = ""
    @State private var editingSubthoughtID: Subthought.ID?
    @State private var editingSubthoughtParentID: Thought.ID?
    @State private var editingSubthoughtText = ""
    @State private var editingPatientID: Patient.ID?
    @State private var editingPatientName = ""
    @State private var editingPatientEmoji = "🙂"
    @State private var isPresentingPatientArrange = false
    @State private var arrangedPatients: [Patient] = []
    @State private var keyMonitor: Any?
    @State private var draggingArrangedPatient: Patient?
    @FocusState private var mainComposerIsFocused: Bool
    @FocusState private var subComposerIsFocused: Bool
    @FocusState private var newPatientNameIsFocused: Bool
    @FocusState private var editingPatientNameIsFocused: Bool
    @FocusState private var editingThoughtFocus: Thought.ID?
    @FocusState private var editingSubthoughtFocus: Subthought.ID?
    @Environment(\.scenePhase) private var scenePhase

    private var selectedPatient: Patient? { viewModel.selectedPatient }
    private var selectedThought: Thought? { viewModel.selectedThought }
    private var canSaveEditedPatient: Bool {
        !editingPatientName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ZStack {
            HStack(alignment: .top, spacing: 10) {
                patientColumn
                Divider()
                    .frame(maxHeight: .infinity)
                    .overlay(Color.secondary.opacity(0.2))
                mainColumn
                Divider()
                    .frame(maxHeight: .infinity)
                    .overlay(Color.secondary.opacity(0.2))
                subColumn
            }
            .padding(.horizontal, 10)
            .padding(.vertical)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            if viewModel.isPresentingNewPatient || editingPatientID != nil || isPresentingPatientArrange {
                Color.black.opacity(0.25)
                    .ignoresSafeArea()
                    .onTapGesture(perform: dismissActiveOverlay)

                Group {
                    if viewModel.isPresentingNewPatient {
                        addPatientOverlay
                    } else if editingPatientID != nil {
                        editPatientOverlay
                    } else if isPresentingPatientArrange {
                        arrangePatientsOverlay
                    }
                }
                .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: viewModel.isPresentingNewPatient)
        .animation(.easeInOut(duration: 0.2), value: editingPatientID)
        .animation(.easeInOut(duration: 0.2), value: isPresentingPatientArrange)
        .onAppear {
            focusMainComposer()
            installKeyMonitor()
        }
        .onDisappear(perform: removeKeyMonitor)
        .onChange(of: viewModel.selectedThoughtID) { _, newValue in
            if newValue == nil {
                subComposerIsFocused = false
                cancelSubthoughtEditing()
            }
        }
        .onChange(of: viewModel.selectedPatientID) { _, _ in
            resetEditingState()
            focusMainComposer()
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

    private var patientColumn: some View {
        VStack(spacing: 12) {
            AddPatientButton(action: presentNewPatient)

            arrangePatientsButton

            ScrollView {
                VStack(spacing: 14) {
                    ForEach(viewModel.patients) { patient in
                        PatientStoryButton(
                            patient: patient,
                            isSelected: patient.id == viewModel.selectedPatientID,
                            action: { selectPatient(patient) },
                            onSecondaryClick: { presentEditPatient(patient) }
                        )
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .frame(width: 70, alignment: .top)
    }

    private var arrangePatientsButton: some View {
        Button(action: presentArrangePatients) {
            VStack(spacing: 6) {
                Image(systemName: "arrow.up.arrow.down.circle")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                Text("Arrange")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(width: 70)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(viewModel.patients.count < 2)
        .opacity(viewModel.patients.count < 2 ? 0.35 : 1)
    }

    private var addPatientOverlay: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("New Person")
                .font(.headline)

            HStack(spacing: 12) {
                EmojiAvatar(
                    emoji: viewModel.newPatientEmoji,
                    size: 48,
                    strokeColor: Color.secondary.opacity(0.4),
                    strokeWidth: 1
                )

                VStack(alignment: .leading, spacing: 6) {
                    ZStack(alignment: .leading) {
                        if viewModel.newPatientName.isEmpty {
                            Text("Name")
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .allowsHitTesting(false)
                        }
                        TextField("", text: $viewModel.newPatientName)
                            .textFieldStyle(.plain)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .foregroundStyle(.primary)
                            .tint(.accentColor)
                            .focused($newPatientNameIsFocused)
                            .accessibilityLabel("Name")
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(composerFieldBackground)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(Color.primary.opacity(0.18), lineWidth: 1)
                    )
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Emoji quick pick")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(viewModel.emojiSuggestions, id: \.self) { emoji in
                            Button(action: {
                                viewModel.newPatientEmoji = emoji
                            }) {
                                Text(emoji)
                                    .font(.title3)
                                    .padding(.vertical, 6)
                                    .padding(.horizontal, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(emoji == viewModel.newPatientEmoji ? Color.accentColor.opacity(0.2) : Color.clear)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            HStack {
                Button("Cancel", role: .cancel, action: dismissNewPatient)
                    .buttonStyle(.bordered)

                Spacer()

                Button("Save", action: saveNewPatient)
                    .buttonStyle(.borderedProminent)
                    .disabled(!viewModel.canSaveNewPatient)
            }
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(sheetBackground)
                .shadow(radius: 20)
        )
        .frame(maxWidth: 320)
        .onAppear {
            DispatchQueue.main.async {
                newPatientNameIsFocused = true
            }
        }
        .onDisappear {
            newPatientNameIsFocused = false
        }
    }

    private var editPatientOverlay: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Edit Person")
                .font(.headline)

            HStack(spacing: 12) {
                EmojiAvatar(
                    emoji: editingPatientEmoji,
                    size: 48,
                    strokeColor: Color.secondary.opacity(0.4),
                    strokeWidth: 1
                )

                VStack(alignment: .leading, spacing: 6) {
                    ZStack(alignment: .leading) {
                        if editingPatientName.isEmpty {
                            Text("Name")
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .allowsHitTesting(false)
                        }
                        TextField("", text: $editingPatientName)
                            .textFieldStyle(.plain)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .foregroundStyle(.primary)
                            .tint(.accentColor)
                            .focused($editingPatientNameIsFocused)
                            .accessibilityLabel("Name")
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(composerFieldBackground)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(Color.primary.opacity(0.18), lineWidth: 1)
                    )
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Emoji quick pick")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(viewModel.emojiSuggestions, id: \.self) { emoji in
                            Button(action: {
                                editingPatientEmoji = emoji
                            }) {
                                Text(emoji)
                                    .font(.title3)
                                    .padding(.vertical, 6)
                                    .padding(.horizontal, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(emoji == editingPatientEmoji ? Color.accentColor.opacity(0.2) : Color.clear)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            HStack(spacing: 12) {
                Button("Cancel", role: .cancel, action: dismissEditPatient)
                    .buttonStyle(.bordered)

                Spacer()

                Button("Delete", role: .destructive, action: deleteEditedPatient)
                    .buttonStyle(.bordered)

                Button("Save", action: saveEditedPatient)
                    .buttonStyle(.borderedProminent)
                    .disabled(!canSaveEditedPatient)
            }
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(sheetBackground)
                .shadow(radius: 20)
        )
        .frame(maxWidth: 320)
        .onAppear {
            DispatchQueue.main.async {
                editingPatientNameIsFocused = true
            }
        }
        .onDisappear {
            editingPatientNameIsFocused = false
        }
    }

    private var arrangePatientsOverlay: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Arrange People")
                .font(.headline)

            Text("Drag to change the order in the sidebar.")
                .font(.caption)
                .foregroundStyle(.secondary)

            ScrollView {
                VStack(spacing: 8) {
                    ForEach(arrangedPatients) { patient in
                        arrangeRow(for: patient)
                            .onDrag {
                                draggingArrangedPatient = patient
                                return NSItemProvider(object: patient.id.uuidString as NSString)
                            }
                            .onDrop(
                                of: [UTType.plainText],
                                delegate: ArrangePatientDropDelegate(
                                    targetPatient: patient,
                                    patients: $arrangedPatients,
                                    draggingPatient: $draggingArrangedPatient
                                )
                            )
                    }

                    Color.clear
                        .frame(height: 1)
                        .onDrop(
                            of: [UTType.plainText],
                            delegate: ArrangePatientDropDelegate(
                                targetPatient: nil,
                                patients: $arrangedPatients,
                                draggingPatient: $draggingArrangedPatient
                            )
                        )
                }
            }
            .frame(maxHeight: 320)

            HStack {
                Button("Cancel", role: .cancel, action: dismissArrangePatients)
                    .buttonStyle(.bordered)

                Spacer()

                Button("Save", action: saveArrangedPatients)
                    .buttonStyle(.borderedProminent)
                    .disabled(arrangedPatients.count < 2)
            }
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(sheetBackground)
                .shadow(radius: 20)
        )
        .frame(maxWidth: 340)
    }

    private var mainColumn: some View {
        VStack(spacing: 16) {
            let composerDisabled = selectedPatient == nil
            VStack(alignment: .leading, spacing: 8) {
                TextField("Share a thought", text: $viewModel.draft)
                    .textFieldStyle(.plain)
                    .padding(.vertical, 10)
                    .padding(.leading, 12)
                    .padding(.trailing, 44)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(composerFieldBackground)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(ThoughtKind.trigger.tintColor, lineWidth: 2)
                    )
                    .overlay(alignment: .trailing) {
                        Text(ThoughtKind.trigger.emoji)
                            .font(.title3)
                            .padding(.trailing, 12)
                            .accessibilityHidden(true)
                    }
                    .submitLabel(.send)
                    .focused($mainComposerIsFocused)
                    .onSubmit(postThought)
                    .onChange(of: viewModel.draft) { _, newValue in
                        guard newValue.count <= viewModel.characterLimit else {
                            viewModel.draft = String(newValue.prefix(viewModel.characterLimit))
                            return
                        }
                    }
                .disabled(composerDisabled)
                .opacity(composerDisabled ? 0.5 : 1)
                if viewModel.isAtCharacterLimit {
                    Text("Character limit reached (\(viewModel.characterLimit)).")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            ScrollView {
                if !viewModel.sortedTimeline.isEmpty {
                    LazyVStack(spacing: 0) {
                        ForEach(viewModel.sortedTimeline) { thought in
                            mainRow(for: thought)
                            Divider()
                        }
                        Color.clear
                            .frame(height: 32)
                            .onDrop(
                                of: [UTType.plainText],
                                delegate: ThoughtDropDelegate(
                                    targetThought: nil,
                                    viewModel: viewModel,
                                    draggingThought: $draggingThought
                                )
                            )
                    }
                } else if selectedPatient != nil {
                    VStack(spacing: 8) {
                        Image(systemName: "text.badge.plus")
                            .font(.title)
                            .foregroundStyle(.secondary)
                        Text("No thoughts yet")
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text("Share a thought for this person to get started.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 40)
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "person.crop.circle")
                            .font(.title)
                            .foregroundStyle(.secondary)
                        Text("No person selected")
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text("Pick someone on the left to see their thoughts.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 40)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }

    private func arrangeRow(for patient: Patient) -> some View {
        HStack(spacing: 12) {
            EmojiAvatar(
                emoji: patient.emoji,
                size: 32,
                strokeColor: Color.secondary.opacity(0.4),
                strokeWidth: 1,
                fillColor: Color.secondary.opacity(0.1)
            )
            Text(patient.name)
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }

    @ViewBuilder
    private func mainRow(for thought: Thought) -> some View {
        let isEditing = editingThoughtID == thought.id
        let row = VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Button(action: { toggleCompletion(thought) }) {
                    Image(systemName: thought.isCompleted ? "checkmark.square.fill" : "square")
                        .foregroundStyle(ThoughtKind.trigger.tintColor)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(thought.isCompleted ? "Mark as not done" : "Mark as done")

                if isEditing {
                    TextField(
                        "Edit thought",
                        text: Binding(
                            get: { editingThoughtText },
                            set: { editingThoughtText = $0 }
                        )
                    )
                    .textFieldStyle(.plain)
                    .submitLabel(.done)
                    .focused($editingThoughtFocus, equals: thought.id)
                    .onSubmit(commitThoughtEditing)
                    .onAppear {
                        editingThoughtFocus = thought.id
                    }
                } else {
                    Text(thought.text)
                        .font(.body)
                        .strikethrough(thought.isCompleted)
                        .foregroundStyle(thought.isCompleted ? .secondary : .primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Image(systemName: "line.3.horizontal")
                    .foregroundStyle(.secondary)
                    .opacity(thought.isCompleted ? 0 : 1)
                    .accessibilityHidden(true)
            }

            HStack(spacing: 24) {
                Button(action: { beginEditingThought(thought) }) {
                    Image(systemName: "pencil")
                        .font(.system(size: 11, weight: .semibold))
                }

                Button(role: .destructive, action: { deleteThought(thought) }) {
                    Image(systemName: "trash")
                        .font(.system(size: 11, weight: .semibold))
                }
            }
            .foregroundStyle(.secondary)
            .buttonStyle(.plain)
            .padding(.leading, 36)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(thought.id == viewModel.selectedThoughtID ? Color.accentColor.opacity(0.12) : Color.clear)
        )
        .overlay(alignment: .leading) {
            if thought.id == viewModel.selectedThoughtID {
                Rectangle()
                    .fill(Color.accentColor)
                    .frame(width: 3)
                    .cornerRadius(1.5)
                    .padding(.vertical, 4)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { selectThought(thought) }

        if thought.isCompleted {
            row
        } else {
            row
                .onDrag {
                    draggingThought = thought
                    return NSItemProvider(object: thought.id.uuidString as NSString)
                }
                .onDrop(
                    of: [UTType.plainText],
                    delegate: ThoughtDropDelegate(
                        targetThought: thought,
                        viewModel: viewModel,
                        draggingThought: $draggingThought
                    )
                )
        }
    }

    private var subColumn: some View {
        let composerDisabled = selectedThought == nil

        return VStack(spacing: 16) {
            TextField("", text: $viewModel.subthoughtDraft)
                .textFieldStyle(.plain)
                .padding(.vertical, 10)
                .padding(.leading, 12)
                .padding(.trailing, 44)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(composerFieldBackground)
                )
                .overlay(alignment: .leading) {
                    if viewModel.subthoughtDraft.isEmpty {
                        TypeBadge(kind: viewModel.subthoughtComposerKind)
                            .padding(.leading, 12)
                            .allowsHitTesting(false)
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(
                            viewModel.subthoughtComposerKind.tintColor.opacity(composerDisabled ? 0.4 : 1),
                            lineWidth: 2
                        )
                )
                .overlay(alignment: .trailing) {
                    Text(viewModel.subthoughtComposerKind.emoji)
                        .font(.title3)
                        .padding(.trailing, 12)
                        .accessibilityHidden(true)
                }
                .disabled(composerDisabled)
                .opacity(composerDisabled ? 0.5 : 1)
                .submitLabel(.return)
                .focused($subComposerIsFocused)
                .onSubmit(postSubthought)
                .accessibilityValue("Type: \(viewModel.subthoughtComposerKind.displayName)")
                .accessibilityLabel("Add a subthought")
                .animation(.easeInOut(duration: 0.15), value: viewModel.subthoughtComposerKind)
                .onChange(of: viewModel.subthoughtDraft) { _, newValue in
                    viewModel.handleNumericShortcutIfNeeded(newValue)
                }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if let thought = selectedThought {
                        let sections = viewModel.subthoughtSections(for: thought)
                        ForEach(Array(sections.indices), id: \.self) { index in
                            let section = sections[index]
                            SubthoughtSectionHeader(kind: section.kind)
                                .padding(.horizontal, 8)
                                .padding(.top, index == 0 ? 0 : 16)
                                .padding(.bottom, 4)

                            ForEach(section.subthoughts) { subthought in
                                subthoughtRow(subthought, in: thought)
                                Divider()
                            }
                        }
                        Color.clear
                            .frame(height: 32)
                            .onDrop(
                                of: [UTType.plainText],
                                delegate: SubthoughtDropDelegate(
                                    targetSubthought: nil,
                                    parentThoughtID: thought.id,
                                    viewModel: viewModel,
                                    draggingSubthought: $draggingSubthought,
                                    draggingParentID: $draggingSubthoughtParentID
                                )
                            )
                    } else if selectedPatient == nil {
                        VStack(spacing: 8) {
                            Image(systemName: "person.3")
                                .font(.title)
                                .foregroundStyle(.secondary)
                            Text("Select a person")
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text("Pick someone on the left to explore their thoughts.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                    } else {
                        VStack(spacing: 8) {
                            Image(systemName: "square.and.pencil")
                                .font(.title)
                                .foregroundStyle(.secondary)
                            Text("No thought selected")
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text("Pick a thought in the middle column to see its subthoughts.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }

    @ViewBuilder
    private func subthoughtRow(
        _ subthought: Subthought,
        in thought: Thought
    ) -> some View {
        let allowsReorder = subthought.kind != .insight && !subthought.isCompleted
        let isEditing = editingSubthoughtID == subthought.id && editingSubthoughtParentID == thought.id
        let row = VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Button(action: { toggleSubthought(subthought, in: thought) }) {
                    let showsCompletedState = subthought.kind == .insight || subthought.isCompleted
                    Image(systemName: showsCompletedState ? "checkmark.square.fill" : "square")
                        .foregroundStyle(subthought.kind.tintColor)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(subthought.isCompleted ? "Mark as not done" : "Mark as done")

                if isEditing {
                    TextField(
                        "Edit subthought",
                        text: Binding(
                            get: { editingSubthoughtText },
                            set: { editingSubthoughtText = $0 }
                        )
                    )
                    .textFieldStyle(.plain)
                    .submitLabel(.done)
                    .focused($editingSubthoughtFocus, equals: subthought.id)
                    .onSubmit(commitSubthoughtEditing)
                    .onAppear {
                        editingSubthoughtFocus = subthought.id
                    }
                } else {
                    let isInsight = subthought.kind == .insight
                    let shouldStrikethrough = subthought.isCompleted && !isInsight
                    Text(subthought.text)
                        .font(.body)
                        .strikethrough(shouldStrikethrough)
                        .foregroundStyle(subthought.isCompleted ? .secondary : .primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Image(systemName: "line.3.horizontal")
                    .foregroundStyle(.secondary)
                    .opacity(allowsReorder ? 1 : 0)
                    .accessibilityHidden(true)
            }

            HStack(spacing: 24) {
                Button(action: { beginEditingSubthought(subthought, in: thought) }) {
                    Image(systemName: "pencil")
                        .font(.system(size: 10.5, weight: .semibold))
                }

                Button(role: .destructive, action: { deleteSubthought(subthought, in: thought) }) {
                    Image(systemName: "trash")
                        .font(.system(size: 10.5, weight: .semibold))
                }
            }
            .foregroundStyle(.secondary)
            .buttonStyle(.plain)
            .padding(.leading, 32)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 8)

        if allowsReorder {
            row
                .onDrag {
                    draggingSubthought = subthought
                    draggingSubthoughtParentID = thought.id
                    return NSItemProvider(object: subthought.id.uuidString as NSString)
                }
                .onDrop(
                    of: [UTType.plainText],
                    delegate: SubthoughtDropDelegate(
                        targetSubthought: subthought,
                        parentThoughtID: thought.id,
                        viewModel: viewModel,
                        draggingSubthought: $draggingSubthought,
                        draggingParentID: $draggingSubthoughtParentID
                    )
                )
        } else {
            row
        }
    }

    private func postThought() {
        if viewModel.postThought() != nil {
            mainComposerIsFocused = false
            focusSubComposer()
        }
    }

    private func deleteThought(_ thought: Thought) {
        let wasSelected = viewModel.selectedThoughtID == thought.id
        viewModel.deleteThought(thought)
        if wasSelected {
            subComposerIsFocused = false
            focusMainComposer()
        }
        if editingThoughtID == thought.id {
            cancelThoughtEditing()
        }
        if editingSubthoughtParentID == thought.id {
            cancelSubthoughtEditing()
        }
    }

    private func dismissActiveOverlay() {
        if viewModel.isPresentingNewPatient {
            dismissNewPatient()
        } else if editingPatientID != nil {
            dismissEditPatient()
        } else if isPresentingPatientArrange {
            dismissArrangePatients()
        }
    }

    private func presentNewPatient() {
        dismissEditPatient()
        dismissArrangePatients()
        viewModel.startNewPatient()
        mainComposerIsFocused = false
        subComposerIsFocused = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            newPatientNameIsFocused = true
        }
    }

    private func dismissNewPatient() {
        viewModel.cancelNewPatient()
        newPatientNameIsFocused = false
    }

    private func saveNewPatient() {
        guard viewModel.saveNewPatient() else { return }
        newPatientNameIsFocused = false
        subComposerIsFocused = false
        focusMainComposer()
    }

    private func selectPatient(_ patient: Patient) {
        resetEditingState()
        viewModel.selectPatient(patient)
        subComposerIsFocused = false
        focusMainComposer()
    }

    private func toggleCompletion(_ thought: Thought) {
        viewModel.toggleCompletion(thought)
    }

    private func selectThought(_ thought: Thought, focusSubComposer shouldFocusSubcomposer: Bool = true) {
        resetEditingState()
        let wasSelected = viewModel.selectedThoughtID == thought.id
        viewModel.selectThought(thought)
        if wasSelected {
            subComposerIsFocused = false
            focusMainComposer()
        } else if shouldFocusSubcomposer {
            focusSubComposer()
        } else {
            mainComposerIsFocused = true
        }
    }

    private func postSubthought() {
        if viewModel.postSubthought() {
            focusSubComposer()
        }
    }

    private func deleteSubthought(_ subthought: Subthought, in thought: Thought) {
        viewModel.deleteSubthought(subthought, in: thought)
        if editingSubthoughtID == subthought.id {
            cancelSubthoughtEditing()
        }
    }

    private func presentEditPatient(_ patient: Patient) {
        if viewModel.isPresentingNewPatient {
            dismissNewPatient()
        }
        dismissArrangePatients()
        editingPatientID = patient.id
        editingPatientName = patient.name
        let trimmedEmoji = patient.emoji.trimmingCharacters(in: .whitespacesAndNewlines)
        editingPatientEmoji = trimmedEmoji.isEmpty ? "🙂" : trimmedEmoji
        mainComposerIsFocused = false
        subComposerIsFocused = false
        DispatchQueue.main.async {
            editingPatientNameIsFocused = true
        }
    }

    private func dismissEditPatient() {
        editingPatientID = nil
        editingPatientName = ""
        editingPatientEmoji = "🙂"
        editingPatientNameIsFocused = false
    }

    private func saveEditedPatient() {
        guard let editingPatientID else { return }
        let trimmed = editingPatientName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        viewModel.updatePatient(editingPatientID, name: trimmed, emoji: editingPatientEmoji)
        dismissEditPatient()
        focusMainComposer()
    }

    private func deleteEditedPatient() {
        guard let editingPatientID else { return }
        viewModel.deletePatient(editingPatientID)
        dismissEditPatient()
        focusMainComposer()
    }

    private func presentArrangePatients() {
        guard viewModel.patients.count > 1 else { return }
        arrangedPatients = viewModel.patients
        dismissNewPatient()
        dismissEditPatient()
        isPresentingPatientArrange = true
        mainComposerIsFocused = false
        subComposerIsFocused = false
    }

    private func dismissArrangePatients() {
        isPresentingPatientArrange = false
        arrangedPatients = []
        draggingArrangedPatient = nil
    }

    private func saveArrangedPatients() {
        guard arrangedPatients.count > 1 else {
            dismissArrangePatients()
            return
        }
        viewModel.reorderPatients(arrangedPatients)
        dismissArrangePatients()
        focusMainComposer()
    }

    private func toggleSubthought(_ subthought: Subthought, in thought: Thought) {
        viewModel.toggleSubthought(subthought, in: thought)
    }

    private func beginEditingThought(_ thought: Thought) {
        editingThoughtID = thought.id
        editingThoughtText = thought.text
        editingThoughtFocus = thought.id
    }

    private func commitThoughtEditing() {
        guard let editingThoughtID else { return }
        let trimmed = editingThoughtText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        viewModel.updateThought(editingThoughtID, newText: trimmed)
        cancelThoughtEditing()
        focusMainComposer()
    }

    private func cancelThoughtEditing() {
        editingThoughtID = nil
        editingThoughtText = ""
        editingThoughtFocus = nil
    }

    private func beginEditingSubthought(_ subthought: Subthought, in thought: Thought) {
        editingSubthoughtID = subthought.id
        editingSubthoughtParentID = thought.id
        editingSubthoughtText = subthought.text
        editingSubthoughtFocus = subthought.id
    }

    private func commitSubthoughtEditing() {
        guard let editingSubthoughtID,
              let parentID = editingSubthoughtParentID else { return }
        let trimmed = editingSubthoughtText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        viewModel.updateSubthought(editingSubthoughtID, in: parentID, newText: trimmed)
        cancelSubthoughtEditing()
        focusSubComposer()
    }

    private func cancelSubthoughtEditing() {
        editingSubthoughtID = nil
        editingSubthoughtParentID = nil
        editingSubthoughtText = ""
        editingSubthoughtFocus = nil
    }

    private func resetEditingState() {
        cancelThoughtEditing()
        cancelSubthoughtEditing()
    }

    private func focusMainComposer() {
        DispatchQueue.main.async {
            mainComposerIsFocused = true
        }
    }

    private func focusSubComposer() {
        DispatchQueue.main.async {
            subComposerIsFocused = true
        }
    }

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { event in
            if handleComposerNavigation(event: event) {
                return nil
            }
            return event
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    private func handleComposerNavigation(event: NSEvent) -> Bool {
        guard mainComposerIsFocused else { return false }
        switch event.keyCode {
        case 125: // down arrow
            moveThoughtSelection(delta: 1)
            return true
        case 126: // up arrow
            moveThoughtSelection(delta: -1)
            return true
        default:
            return false
        }
    }

    private func moveThoughtSelection(delta: Int) {
        let timeline = viewModel.sortedTimeline
        guard !timeline.isEmpty else { return }

        if let selectedID = viewModel.selectedThoughtID,
           let currentIndex = timeline.firstIndex(where: { $0.id == selectedID }) {
            let newIndex = max(0, min(timeline.count - 1, currentIndex + delta))
            guard newIndex != currentIndex else { return }
            selectThought(timeline[newIndex], focusSubComposer: false)
        } else {
            let index = delta >= 0 ? 0 : timeline.count - 1
            selectThought(timeline[index], focusSubComposer: false)
        }
    }
}

private struct SubthoughtSectionHeader: View {
    let kind: ThoughtKind

    var body: some View {
        HStack {
            Text(kind.sectionTitle)
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .accessibilityAddTraits(.isHeader)
    }
}

private struct TypeBadge: View {
    let kind: ThoughtKind

    var body: some View {
        Text(kind.displayName)
            .font(.caption2)
            .fontWeight(.semibold)
            .foregroundStyle(kind.tintColor)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(kind.tintColor.opacity(0.12))
            .clipShape(Capsule())
    }
}

private struct PatientStoryButton: View {
    let patient: Patient
    let isSelected: Bool
    let action: () -> Void
    let onSecondaryClick: (() -> Void)?

    init(
        patient: Patient,
        isSelected: Bool,
        action: @escaping () -> Void,
        onSecondaryClick: (() -> Void)? = nil
    ) {
        self.patient = patient
        self.isSelected = isSelected
        self.action = action
        self.onSecondaryClick = onSecondaryClick
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                EmojiAvatar(
                    emoji: patient.emoji,
                    size: 42,
                    strokeColor: isSelected ? Color.accentColor : Color.secondary.opacity(0.4),
                    strokeWidth: isSelected ? 2.5 : 1.2
                )
                Text(patient.name)
                    .font(.caption)
                    .fontWeight(isSelected ? .semibold : .regular)
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .lineLimit(1)
            }
            .frame(width: 70)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay {
            if let onSecondaryClick {
                RightClickCatcher(onRightClick: onSecondaryClick)
            }
        }
    }
}

private struct AddPatientButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .strokeBorder(Color.secondary.opacity(0.4), lineWidth: 1.2)
                        .background(Circle().fill(Color.secondary.opacity(0.08)))
                        .frame(width: 42, height: 42)
                    Image(systemName: "plus")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
                Text("Add")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(width: 70)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct EmojiAvatar: View {
    let emoji: String
    var size: CGFloat = 48
    var strokeColor: Color = Color.secondary.opacity(0.4)
    var strokeWidth: CGFloat = 1
    var fillColor: Color = Color.secondary.opacity(0.08)

    private var displayEmoji: String {
        let trimmed = emoji.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "🙂" : trimmed
    }

    var body: some View {
        Circle()
            .fill(fillColor)
            .overlay(
                Circle()
                    .strokeBorder(strokeColor, lineWidth: strokeWidth)
            )
            .frame(width: size, height: size)
            .overlay {
                GeometryReader { proxy in
                    Text(displayEmoji)
                        .font(.system(size: size * 0.6))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }
}

private struct RightClickCatcher: NSViewRepresentable {
    let onRightClick: () -> Void

    func makeNSView(context: Context) -> RightClickCatcherView {
        let view = RightClickCatcherView()
        view.onRightClick = onRightClick
        return view
    }

    func updateNSView(_ nsView: RightClickCatcherView, context: Context) {
        nsView.onRightClick = onRightClick
    }

    final class RightClickCatcherView: NSView {
        var onRightClick: (() -> Void)?

        override func hitTest(_ point: NSPoint) -> NSView? {
            guard let event = window?.currentEvent ?? NSApp.currentEvent else { return nil }
            let isSecondaryClick = event.type == .rightMouseDown ||
                event.type == .otherMouseDown ||
                (event.type == .leftMouseDown && event.modifierFlags.contains(.control))
            return isSecondaryClick ? self : nil
        }

        override func rightMouseDown(with event: NSEvent) {
            onRightClick?()
        }

        override func otherMouseDown(with event: NSEvent) {
            onRightClick?()
        }
    }
}

private struct ArrangePatientDropDelegate: DropDelegate {
    let targetPatient: Patient?
    @Binding var patients: [Patient]
    @Binding var draggingPatient: Patient?

    func dropEntered(info: DropInfo) {
        guard let draggingPatient else { return }
        guard draggingPatient.id != targetPatient?.id else { return }
        guard let fromIndex = patients.firstIndex(where: { $0.id == draggingPatient.id }) else { return }

        let toIndex: Int
        if let targetPatient,
           let targetIndex = patients.firstIndex(where: { $0.id == targetPatient.id }) {
            toIndex = targetIndex > fromIndex ? targetIndex + 1 : targetIndex
        } else {
            toIndex = patients.count
        }

        if toIndex != fromIndex && toIndex != fromIndex + 1 {
            withAnimation(.easeInOut(duration: 0.15)) {
                patients.move(fromOffsets: IndexSet(integer: fromIndex), toOffset: toIndex)
            }
        }
    }

    func performDrop(info: DropInfo) -> Bool {
        draggingPatient = nil
        return true
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func validateDrop(info: DropInfo) -> Bool {
        draggingPatient != nil
    }
}

private struct ThoughtDropDelegate: DropDelegate {
    let targetThought: Thought?
    let viewModel: ThoughtzViewModel
    @Binding var draggingThought: Thought?

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func validateDrop(info: DropInfo) -> Bool {
        draggingThought != nil
    }

    func dropEntered(info: DropInfo) {
        guard let draggingThought else { return }
        guard !draggingThought.isCompleted else { return }
        if let targetThought, targetThought.isCompleted { return }
        withAnimation(.easeInOut(duration: 0.15)) {
            viewModel.reorderThoughts(draggingThought: draggingThought, targetThought: targetThought)
        }
    }

    func performDrop(info: DropInfo) -> Bool {
        draggingThought = nil
        return true
    }
}

private struct SubthoughtDropDelegate: DropDelegate {
    let targetSubthought: Subthought?
    let parentThoughtID: Thought.ID
    let viewModel: ThoughtzViewModel
    @Binding var draggingSubthought: Subthought?
    @Binding var draggingParentID: Thought.ID?

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func validateDrop(info: DropInfo) -> Bool {
        draggingSubthought != nil && draggingParentID == parentThoughtID
    }

    func dropEntered(info: DropInfo) {
        guard let draggingSubthought,
              let draggingParentID,
              draggingParentID == parentThoughtID,
              !draggingSubthought.isCompleted else { return }
        withAnimation(.easeInOut(duration: 0.15)) {
            viewModel.reorderSubthoughts(
                draggingSubthought: draggingSubthought,
                targetSubthought: targetSubthought,
                parentThoughtID: parentThoughtID
            )
        }
    }

    func performDrop(info: DropInfo) -> Bool {
        draggingSubthought = nil
        draggingParentID = nil
        return true
    }
}

#Preview {
    MacRootView()
}

#endif
