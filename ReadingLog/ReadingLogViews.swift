import SwiftUI

private enum ReadingAuthMode: String, CaseIterable {
    case signIn
    case signUp
    case forgot
}

struct ReadingLogRootView: View {
    @Environment(ReadingLogStore.self) private var store

    var body: some View {
        Group {
            switch store.authState {
            case .loading:
                NativeLoadingView(message: "Loading your reading workspace…")
            case .signedOut:
                ReadingLogAuthView()
            case .signedIn:
                ReadingLogShell()
            }
        }
        .tint(NativeTheme.teal)
        .background(NativeTheme.bone.ignoresSafeArea())
        .task { await store.start() }
        .onOpenURL { store.handleDeepLink($0) }
    }
}

struct ReadingLogAuthView: View {
    @Environment(ReadingLogStore.self) private var store
    @State private var mode: ReadingAuthMode = .signIn
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var confirmation = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("READING LOG", systemImage: "book.closed.fill")
                            .font(.caption.weight(.bold))
                            .tracking(1.4)
                            .foregroundStyle(NativeTheme.copper)
                        Text("A calmer way to keep every book moving.")
                            .font(.system(size: 36, weight: .bold, design: .serif))
                            .foregroundStyle(.white)
                        Text("Keep your library, progress, notes, and goals together wherever you read.")
                            .foregroundStyle(.white.opacity(0.76))
                    }

                    VStack(alignment: .leading, spacing: 18) {
                        Picker("Account action", selection: $mode) {
                            Text("Sign in").tag(ReadingAuthMode.signIn)
                            Text("Create account").tag(ReadingAuthMode.signUp)
                        }
                        .pickerStyle(.segmented)

                        if mode != .forgot {
                            VStack(spacing: 9) {
                                Text("Continue securely with").font(.caption).foregroundStyle(NativeTheme.muted)
                                ForEach(NativeOAuthProvider.allCases) { provider in
                                    Button {
                                        Task { await store.signIn(provider: provider) }
                                    } label: {
                                        Label(store.isBusy ? "Connecting…" : "Continue with \(provider.title)", systemImage: provider.systemImage)
                                            .frame(maxWidth: .infinity, minHeight: 42)
                                    }
                                    .buttonStyle(.bordered)
                                    .tint(NativeTheme.forest)
                                    .disabled(store.isBusy)
                                    .accessibilityHint("Opens a secure \(provider.title) sign-in page.")
                                }
                            }
                        }

                        if mode == .signUp {
                            TextField("Full name", text: $name).textContentType(.name)
                        }
                        TextField("Email address", text: $email)
                            .textContentType(.emailAddress)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                        if mode != .forgot {
                            SecureField(mode == .signIn ? "Password" : "Password · 8+ characters", text: $password)
                                .textContentType(mode == .signIn ? .password : .newPassword)
                        }
                        if mode == .signUp {
                            SecureField("Confirm password", text: $confirmation).textContentType(.newPassword)
                        }

                        if !store.errorMessage.isEmpty { NativeErrorView(message: store.errorMessage) }
                        if !store.noticeMessage.isEmpty {
                            Label(store.noticeMessage, systemImage: "checkmark.circle.fill")
                                .font(.subheadline)
                                .foregroundStyle(NativeTheme.teal)
                        }

                        Button(actionTitle) { submit() }
                            .buttonStyle(.borderedProminent)
                            .tint(NativeTheme.forest)
                            .frame(maxWidth: .infinity)
                            .disabled(store.isBusy)

                        if mode == .signIn {
                            Button("Forgot password?") { mode = .forgot }
                                .frame(maxWidth: .infinity)
                        } else if mode == .forgot {
                            Button("Return to sign in") { mode = .signIn }
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(20)
                    .background(NativeTheme.paper)
                    .clipShape(RoundedRectangle(cornerRadius: 22))
                }
                .padding(20)
            }
            .background(NativeTheme.deepForest.ignoresSafeArea())
            .scrollDismissesKeyboard(.interactively)
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var actionTitle: String {
        switch mode {
        case .signIn: "Sign in"
        case .signUp: "Create account"
        case .forgot: "Send reset link"
        }
    }

    private func submit() {
        Task {
            switch mode {
            case .signIn:
                await store.signIn(email: email, password: password)
            case .signUp:
                guard password == confirmation else { store.errorMessage = "The passwords do not match."; return }
                await store.signUp(name: name, email: email, password: password)
            case .forgot:
                await store.sendPasswordReset(email: email)
            }
        }
    }
}

private enum ReadingTab: Hashable {
    case dashboard, library, goals, notes, account
}

struct ReadingLogShell: View {
    @Environment(ReadingLogStore.self) private var store
    @State private var selectedTab: ReadingTab = .dashboard
    @State private var showCoach = false

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack { ReadingDashboardView(showCoach: $showCoach) }
                .tabItem { Label("Today", systemImage: "sun.max") }
                .tag(ReadingTab.dashboard)
            NavigationStack { ReadingLibraryView() }
                .tabItem { Label("Library", systemImage: "books.vertical") }
                .tag(ReadingTab.library)
            NavigationStack { ReadingGoalsView() }
                .tabItem { Label("Goals", systemImage: "target") }
                .tag(ReadingTab.goals)
            NavigationStack { ReadingNotesView() }
                .tabItem { Label("Notes", systemImage: "note.text") }
                .tag(ReadingTab.notes)
            NavigationStack { ReadingAccountView() }
                .tabItem { Label("Account", systemImage: "person.crop.circle") }
                .tag(ReadingTab.account)
        }
        .sheet(isPresented: $showCoach) { ReadingCoachView() }
        .onChange(of: store.authState) { _, state in
            if case .signedOut = state { selectedTab = .dashboard }
        }
    }
}

struct ReadingDashboardView: View {
    @Environment(ReadingLogStore.self) private var store
    @Binding var showCoach: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                NativeSectionHeader(title: "Good reading, \(store.currentUser?.name.split(separator: " ").first.map(String.init) ?? "there")", subtitle: "A quiet snapshot of your reading rhythm.")
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    NativeMetricCard(label: "Books finished", value: "\(store.finishedBooks.count)", detail: "Keep the streak gentle")
                    NativeMetricCard(label: "Pages logged", value: "\(store.completedPages)", detail: "Across your timeline")
                }
                HStack {
                    Label("Reading Coach", systemImage: "sparkles")
                        .font(.headline)
                    Spacer()
                    Button("Ask") { showCoach = true }
                        .buttonStyle(.borderedProminent)
                        .tint(NativeTheme.forest)
                }
                .padding(16)
                .background(NativeTheme.forest)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                NativeSectionHeader(title: "Currently reading", subtitle: "Pick up where you left off.")
                if store.readingBooks.isEmpty {
                    NativeEmptyView(icon: "book.closed", title: "Nothing in progress", message: "Add a book to start your next reading rhythm.")
                } else {
                    ForEach(store.readingBooks) { book in
                        ReadingBookSummaryCard(book: book)
                    }
                }
                NativeSectionHeader(title: "Next small step", subtitle: "The workspace keeps the action simple.")
                VStack(alignment: .leading, spacing: 9) {
                    Label("Add a book from Library", systemImage: "plus.circle")
                    Label("Log a page, percentage, or chapter", systemImage: "checkmark.circle")
                    Label("Save a thought without losing the context", systemImage: "text.quote")
                }
                .font(.subheadline)
                .foregroundStyle(NativeTheme.muted)
                .nativeCard()
            }
            .padding(18)
        }
        .background(NativeTheme.bone)
        .navigationTitle("Reading Log")
    }
}

struct ReadingBookSummaryCard: View {
    let book: ReadingBook

    var body: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 9)
                .fill(NativeTheme.deepForest)
                .frame(width: 54, height: 76)
                .overlay(Text(book.title.prefix(1)).font(.title2.weight(.bold)).foregroundStyle(NativeTheme.copper))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(book.title).font(.headline)
                Text(book.authors).font(.subheadline).foregroundStyle(NativeTheme.muted)
                ProgressView(value: 0.42).tint(NativeTheme.teal)
                Text("42% complete · Keep going at your pace").font(.caption).foregroundStyle(NativeTheme.muted)
            }
            Spacer(minLength: 0)
        }
        .nativeCard()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Currently reading \(book.title) by \(book.authors), 42 percent complete")
    }
}

struct ReadingLibraryView: View {
    @Environment(ReadingLogStore.self) private var store
    @State private var search = ""
    @State private var showAddBook = false

    private var filteredBooks: [ReadingBook] {
        guard !search.isEmpty else { return store.books }
        return store.books.filter { $0.title.localizedCaseInsensitiveContains(search) || $0.authors.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        List {
            if filteredBooks.isEmpty {
                NativeEmptyView(icon: "books.vertical", title: "Your library is ready", message: "Add a book from a link, title, or ISBN when you are ready.")
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else {
                ForEach(filteredBooks) { book in
                    NavigationLink(value: book.id) {
                        HStack(spacing: 12) {
                            Image(systemName: book.status == .finished ? "checkmark.seal.fill" : "book.closed.fill")
                                .foregroundStyle(book.status == .finished ? NativeTheme.teal : NativeTheme.copper)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(book.title).font(.headline)
                                Text(book.authors).font(.subheadline).foregroundStyle(NativeTheme.muted)
                            }
                            Spacer()
                            Text(book.status.title).font(.caption.weight(.semibold)).foregroundStyle(NativeTheme.muted)
                        }
                        .padding(.vertical, 6)
                    }
                }
            }
        }
        .listStyle(.plain)
        .searchable(text: $search, prompt: "Search books")
        .navigationTitle("Library")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showAddBook = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Add a book")
            }
        }
        .navigationDestination(for: String.self) { ReadingBookDetailView(bookID: $0) }
        .sheet(isPresented: $showAddBook) { ReadingAddBookView() }
    }
}

struct ReadingBookDetailView: View {
    @Environment(ReadingLogStore.self) private var store
    let bookID: String
    @State private var showProgress = false

    private var book: ReadingBook? { store.books.first(where: { $0.id == bookID }) }

    var body: some View {
        ScrollView {
            if let book {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 16) {
                        RoundedRectangle(cornerRadius: 12).fill(NativeTheme.deepForest).frame(width: 86, height: 122)
                            .overlay(Text(book.title.prefix(1)).font(.largeTitle.weight(.bold)).foregroundStyle(NativeTheme.copper))
                        VStack(alignment: .leading, spacing: 6) {
                            Text(book.title).font(.title2.weight(.bold))
                            Text(book.authors).foregroundStyle(NativeTheme.muted)
                            Text(book.status.title).font(.caption.weight(.bold)).foregroundStyle(NativeTheme.teal)
                        }
                    }
                    NativeSectionHeader(title: "Reading timeline", subtitle: "Progress stays attached to the book.")
                    ForEach(store.progress.filter { $0.bookID == bookID }) { item in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(item.progress).font(.headline)
                            if let note = item.note { Text(note).font(.subheadline).foregroundStyle(NativeTheme.muted) }
                            Text(item.createdAt).font(.caption).foregroundStyle(NativeTheme.muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .nativeCard()
                    }
                    Button("Log progress") { showProgress = true }
                        .buttonStyle(.borderedProminent)
                        .tint(NativeTheme.forest)
                }
                .padding(18)
            } else {
                NativeEmptyView(icon: "questionmark.folder", title: "Book unavailable", message: "Return to Library and choose another title.")
                    .padding(18)
            }
        }
        .background(NativeTheme.bone)
        .navigationTitle(book?.title ?? "Book")
        .sheet(isPresented: $showProgress) { ReadingProgressView(bookID: bookID, title: book?.title ?? "Book") }
    }
}

struct ReadingAddBookView: View {
    @Environment(ReadingLogStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var authors = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Book details") {
                    TextField("Title or ISBN", text: $title)
                    TextField("Author", text: $authors)
                }
                Section {
                    Text("You can edit metadata later. This keeps adding a book quick and forgiving.")
                        .font(.footnote)
                        .foregroundStyle(NativeTheme.muted)
                }
            }
            .navigationTitle("Add a book")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        Task { await store.addBook(title: title, authors: authors); if store.errorMessage.isEmpty { dismiss() } }
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isBusy)
                }
            }
        }
    }
}

struct ReadingProgressView: View {
    @Environment(ReadingLogStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let bookID: String
    let title: String
    @State private var value = ""
    @State private var note = ""

    var body: some View {
        NavigationStack {
            Form {
                Section(title) {
                    TextField("Page 42, 35%, or Chapter 4", text: $value)
                    TextField("Optional reflection", text: $note, axis: .vertical)
                }
            }
            .navigationTitle("Log progress")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task { await store.recordProgress(bookID: bookID, value: value, note: note); if store.errorMessage.isEmpty { dismiss() } }
                    }
                    .disabled(value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isBusy)
                }
            }
        }
    }
}

struct ReadingGoalsView: View {
    @Environment(ReadingLogStore.self) private var store
    @State private var books = 24
    @State private var pages = 6000
    @State private var minutes = 180

    var body: some View {
        Form {
            Section {
                NativeSectionHeader(title: "Make a goal you can return to", subtitle: "Reading Log uses these targets to shape your dashboard—not to judge your pace.")
                    .listRowInsets(EdgeInsets())
            }
            Section("Yearly targets") {
                Stepper("Books: \(books)", value: $books, in: 1...200)
                Stepper("Pages: \(pages)", value: $pages, in: 1...100_000, step: 100)
                Stepper("Weekly minutes: \(minutes)", value: $minutes, in: 1...2_000, step: 15)
            }
            Section {
                Button("Save goal") { Task { await store.saveGoal(books: books, pages: pages, weeklyMinutes: minutes) } }
                    .buttonStyle(.borderedProminent)
                    .tint(NativeTheme.forest)
            }
            if let goal = store.goal {
                Section("Current goal") {
                    Text("\(goal.targetBooks) books · \(goal.targetPages) pages · \(goal.weeklyMinutes) minutes each week")
                        .foregroundStyle(NativeTheme.muted)
                }
            }
        }
        .navigationTitle("Goals")
        .onAppear {
            if let goal = store.goal { books = goal.targetBooks; pages = goal.targetPages; minutes = goal.weeklyMinutes }
        }
    }
}

struct ReadingNotesView: View {
    @Environment(ReadingLogStore.self) private var store

    var body: some View {
        List {
            if store.notes.isEmpty {
                NativeEmptyView(icon: "note.text", title: "No notes yet", message: "Save a thought, quote, highlight, or review from a book detail screen.")
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else {
                ForEach(store.notes) { note in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(note.noteType).font(.caption.weight(.bold)).foregroundStyle(NativeTheme.teal)
                        Text(note.body).font(.body)
                        if let locator = note.locator { Text(locator).font(.caption).foregroundStyle(NativeTheme.muted) }
                    }
                    .padding(.vertical, 6)
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Notes")
    }
}

struct ReadingAccountView: View {
    @Environment(ReadingLogStore.self) private var store
    @State private var showDelete = false

    var body: some View {
        Form {
            Section("Profile") {
                Label(store.currentUser?.name ?? "Reader", systemImage: "person.crop.circle.fill")
                Text(store.currentUser?.email ?? "")
                    .font(.subheadline)
                    .foregroundStyle(NativeTheme.muted)
            }
            Section("What happens next") {
                Text("Your account keeps books, progress, notes, and goals in the same Reading Log workspace used on the web.")
                    .font(.subheadline)
                    .foregroundStyle(NativeTheme.muted)
            }
            if !store.noticeMessage.isEmpty { Text(store.noticeMessage).foregroundStyle(NativeTheme.teal) }
            if !store.errorMessage.isEmpty { Text(store.errorMessage).foregroundStyle(NativeTheme.red) }
            Section {
                Button("Sign out") { Task { await store.signOut() } }
                Button("Permanently delete account", role: .destructive) { showDelete = true }
            }
        }
        .navigationTitle("Account")
        .sheet(isPresented: $showDelete) { ReadingDeleteAccountView() }
    }
}

struct ReadingDeleteAccountView: View {
    @Environment(ReadingLogStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var confirmation = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("This cannot be undone") {
                    Text("Deleting your account removes your Reading Log records and signs you out after confirmed success.")
                        .foregroundStyle(NativeTheme.red)
                    TextField("Type DELETE", text: $confirmation)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                }
                Section {
                    Button("Delete my account", role: .destructive) {
                        Task { await store.deleteAccount(); if store.errorMessage.isEmpty { dismiss() } }
                    }
                    .disabled(confirmation != "DELETE" || store.isBusy)
                }
            }
            .navigationTitle("Delete account")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}

struct ReadingCoachView: View {
    @Environment(ReadingLogStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var question = ""

    private let suggestions = ["Explain my reading activity", "Summarize my notes", "How do I add a book?", "Help me set a goal"]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(store.coachMessages.enumerated()), id: \.offset) { _, message in
                            Text(message.content)
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(message.role == "user" ? NativeTheme.teal.opacity(0.14) : NativeTheme.paper)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                                .accessibilityLabel("\(message.role == "user" ? "You" : "Reading Coach"): \(message.content)")
                        }
                    }
                    .padding(16)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(suggestions, id: \.self) { suggestion in
                            Button(suggestion) { question = suggestion }
                                .buttonStyle(.bordered)
                                .tint(NativeTheme.forest)
                        }
                    }
                    .padding(.horizontal, 16)
                }
                HStack(alignment: .bottom, spacing: 8) {
                    TextField("Ask about your reading…", text: $question, axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                    Button("Send") {
                        let next = question
                        question = ""
                        Task { await store.askCoach(question: next, view: "dashboard") }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(NativeTheme.forest)
                    .disabled(question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isBusy)
                }
                .padding(12)
                .background(NativeTheme.paper)
            }
            .background(NativeTheme.bone)
            .navigationTitle("Reading Coach")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }
    }
}

#Preview("Reading Log dashboard") {
    let store = ReadingLogStore(configuration: .preview)
    return ReadingLogRootView().environment(store)
}
