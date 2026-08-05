import SwiftUI

private enum PupAuthMode: String, CaseIterable {
    case signIn
    case signUp
    case forgot
}

struct PupCircleRootView: View {
    @Environment(PupCircleStore.self) private var store

    var body: some View {
        Group {
            switch store.authState {
            case .loading:
                NativeLoadingView(message: "Loading your PupCircle workspace…")
            case .signedOut:
                PupCircleAuthView()
            case .signedIn:
                PupCircleShell()
            }
        }
        .tint(NativeTheme.teal)
        .background(NativeTheme.bone.ignoresSafeArea())
        .task { await store.start() }
        .onOpenURL { store.handleDeepLink($0) }
    }
}

struct PupCircleAuthView: View {
    @Environment(PupCircleStore.self) private var store
    @State private var mode: PupAuthMode = .signIn
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var confirmation = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("PUPCIRCLE", systemImage: "pawprint.fill")
                            .font(.caption.weight(.bold))
                            .tracking(1.4)
                            .foregroundStyle(NativeTheme.copper)
                        Text("Local connections for you and your dog.")
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Text("Browse thoughtfully, share what your dog needs, and build trust one conversation at a time.")
                            .foregroundStyle(.white.opacity(0.76))
                    }
                    VStack(alignment: .leading, spacing: 18) {
                        Picker("Account action", selection: $mode) {
                            Text("Log in").tag(PupAuthMode.signIn)
                            Text("Create account").tag(PupAuthMode.signUp)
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

                        if mode == .signUp { TextField("Full name", text: $name).textContentType(.name) }
                        TextField("Email address", text: $email)
                            .textContentType(.emailAddress)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                        if mode != .forgot {
                            SecureField(mode == .signIn ? "Password" : "Password · 8+ characters", text: $password)
                                .textContentType(mode == .signIn ? .password : .newPassword)
                        }
                        if mode == .signUp { SecureField("Confirm password", text: $confirmation).textContentType(.newPassword) }
                        if !store.errorMessage.isEmpty { NativeErrorView(message: store.errorMessage) }
                        if !store.noticeMessage.isEmpty { Text(store.noticeMessage).font(.subheadline).foregroundStyle(NativeTheme.teal) }

                        Button(actionTitle) { submit() }
                            .buttonStyle(.borderedProminent)
                            .tint(NativeTheme.forest)
                            .frame(maxWidth: .infinity)
                            .disabled(store.isBusy)
                        if mode == .signIn {
                            Button("Forgot password?") { mode = .forgot }.frame(maxWidth: .infinity)
                        } else if mode == .forgot {
                            Button("Return to login") { mode = .signIn }.frame(maxWidth: .infinity)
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
        case .signIn: "Log in"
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

private enum PupTab: Hashable {
    case browse, post, messages, workspace, account
}

struct PupCircleShell: View {
    @State private var selectedTab: PupTab = .browse

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack { PupBrowseView() }
                .tabItem { Label("Browse", systemImage: "magnifyingglass") }
                .tag(PupTab.browse)
            NavigationStack { PupPostView() }
                .tabItem { Label("Post", systemImage: "plus.circle") }
                .tag(PupTab.post)
            NavigationStack { PupMessagesView() }
                .tabItem { Label("Messages", systemImage: "bubble.left.and.bubble.right") }
                .tag(PupTab.messages)
            NavigationStack { PupWorkspaceView() }
                .tabItem { Label("Workspace", systemImage: "square.grid.2x2") }
                .tag(PupTab.workspace)
            NavigationStack { PupAccountView() }
                .tabItem { Label("Account", systemImage: "person.crop.circle") }
                .tag(PupTab.account)
        }
    }
}

struct PupBrowseView: View {
    @Environment(PupCircleStore.self) private var store
    @State private var selectedListing: PupListing?
    @State private var showMatchAdvisor = false

    var body: some View {
        List {
            Section {
                Picker("Connection type", selection: Binding(get: { store.category }, set: { store.category = $0 })) {
                    ForEach(PupCategory.allCases) { category in Text(category.title).tag(category) }
                }
                .pickerStyle(.segmented)
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
            }
            if store.listings.isEmpty {
                NativeEmptyView(icon: "pawprint", title: "No listings yet", message: "Try a different search or check back soon for new local connections.")
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else {
                ForEach(store.listings) { listing in
                    Button { selectedListing = listing } label: {
                        PupListingCard(listing: listing, isFavorite: store.favoriteIDs.contains(listing.id))
                    }
                    .buttonStyle(.plain)
                    .listRowInsets(EdgeInsets(top: 7, leading: 0, bottom: 7, trailing: 0))
                    .listRowSeparator(.hidden)
                }
            }
        }
        .listStyle(.plain)
        .searchable(text: Binding(get: { store.search }, set: { store.search = $0 }), prompt: "Search by dog, breed, or area")
        .navigationTitle("PupCircle")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Match") { showMatchAdvisor = true }
                    .buttonStyle(.borderedProminent)
                    .tint(NativeTheme.forest)
                    .accessibilityLabel("Open Match Advisor")
            }
        }
        .task(id: "\(store.search)-\(store.category.rawValue)") {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            await store.reloadListings()
        }
        .sheet(item: $selectedListing) { listing in PupListingDetailView(listing: listing) }
        .sheet(isPresented: $showMatchAdvisor) { PupMatchAdvisorView() }
    }
}

struct PupListingCard: View {
    let listing: PupListing
    let isFavorite: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                RoundedRectangle(cornerRadius: 14)
                    .fill(NativeTheme.deepForest)
                    .frame(height: 140)
                    .overlay(Image(systemName: "pawprint.fill").font(.largeTitle).foregroundStyle(NativeTheme.copper))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text(listing.category.title.uppercased()).font(.caption.weight(.bold)).tracking(1).foregroundStyle(NativeTheme.teal)
                    Text(listing.dogName).font(.title3.weight(.bold)).foregroundStyle(NativeTheme.ink)
                    Text(listing.breed).font(.subheadline).foregroundStyle(NativeTheme.muted)
                    Label(listing.location, systemImage: "mappin.and.ellipse").font(.caption).foregroundStyle(NativeTheme.muted)
                    Spacer(minLength: 0)
                    Text(listing.feeLabel).font(.caption.weight(.semibold)).foregroundStyle(NativeTheme.copper)
                }
                Spacer(minLength: 0)
            }
            Text(listing.description).font(.subheadline).foregroundStyle(NativeTheme.muted).lineLimit(3)
            HStack {
                ForEach(listing.traits.prefix(3), id: \.self) { trait in
                    Text(trait).font(.caption).padding(.horizontal, 8).padding(.vertical, 5).background(NativeTheme.teal.opacity(0.10)).clipShape(Capsule())
                }
                Spacer()
                Image(systemName: isFavorite ? "heart.fill" : "heart").foregroundStyle(isFavorite ? NativeTheme.red : NativeTheme.muted)
            }
        }
        .padding(14)
        .background(NativeTheme.paper)
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(NativeTheme.line, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(listing.dogName), \(listing.category.title), \(listing.breed), \(listing.location)")
    }
}

struct PupListingDetailView: View {
    @Environment(PupCircleStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let listing: PupListing
    @State private var note = ""
    @State private var showRequest = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    RoundedRectangle(cornerRadius: 18).fill(NativeTheme.deepForest).frame(height: 210)
                        .overlay(Image(systemName: "pawprint.fill").font(.system(size: 60)).foregroundStyle(NativeTheme.copper))
                    Text(listing.dogName).font(.largeTitle.weight(.bold))
                    Text("\(listing.breed) · \(listing.location)").foregroundStyle(NativeTheme.muted)
                    Text(listing.description).font(.body)
                    Text("What happens next?").font(.headline)
                    Text("Saving keeps this listing nearby. A request starts a conversation; PupCircle never assumes an adoption, playdate, or sitting arrangement is complete.")
                        .font(.subheadline).foregroundStyle(NativeTheme.muted)
                    HStack {
                        Button(store.favoriteIDs.contains(listing.id) ? "Saved" : "Save") { Task { await store.setFavorite(listing) } }
                            .buttonStyle(.bordered)
                            .tint(NativeTheme.forest)
                        Button("Send request") { showRequest = true }
                            .buttonStyle(.borderedProminent)
                            .tint(NativeTheme.forest)
                    }
                }
                .padding(18)
            }
            .background(NativeTheme.bone)
            .navigationTitle(listing.dogName)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            .sheet(isPresented: $showRequest) {
                NavigationStack {
                    Form {
                        Section("Your note") { TextField("Introduce yourself and share what you need", text: $note, axis: .vertical) }
                    }
                    .navigationTitle("Send request")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showRequest = false } }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Send") { Task { await store.requestBooking(for: listing, note: note); if store.errorMessage.isEmpty { showRequest = false } } }
                        }
                    }
                }
            }
        }
    }
}

struct PupPostView: View {
    @Environment(PupCircleStore.self) private var store
    @State private var showEditor = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                NativeSectionHeader(title: "Share what your dog needs", subtitle: "A clear listing helps the right local person start a safe conversation.")
                NativeEmptyView(icon: "square.and.pencil", title: "Create a thoughtful listing", message: "Choose adoption, playdate, or sitting. You can add photos and availability as the listing grows.")
                Button("Create listing") { showEditor = true }
                    .buttonStyle(.borderedProminent)
                    .tint(NativeTheme.forest)
                    .frame(maxWidth: .infinity)
            }
            .padding(18)
        }
        .background(NativeTheme.bone)
        .navigationTitle("Post")
        .sheet(isPresented: $showEditor) { PupNewListingView() }
    }
}

struct PupNewListingView: View {
    @Environment(PupCircleStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var draft = PupListingDraft()

    var body: some View {
        NavigationStack {
            Form {
                Section("About the dog") {
                    TextField("Dog name", text: $draft.dogName)
                    TextField("Breed", text: $draft.breed)
                    TextField("Area", text: $draft.location)
                }
                Section("Connection type") {
                    Picker("Type", selection: $draft.category) {
                        ForEach(PupCategory.allCases.filter { $0 != .all }) { Text($0.title).tag($0) }
                    }
                    TextField("Schedule", text: $draft.schedule)
                    TextField("Description", text: $draft.description, axis: .vertical)
                }
            }
            .navigationTitle("New listing")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Publish") { Task { await store.createListing(draft); if store.errorMessage.isEmpty { dismiss() } } }
                        .disabled(draft.dogName.isEmpty || draft.breed.isEmpty || draft.location.isEmpty || store.isBusy)
                }
            }
        }
    }
}

struct PupMessagesView: View {
    @Environment(PupCircleStore.self) private var store
    @State private var message = ""

    var body: some View {
        VStack {
            if store.messages.isEmpty {
                NativeEmptyView(icon: "bubble.left.and.bubble.right", title: "Your conversations live here", message: "When you send a request or message an owner, keep the details and next steps in one safe thread.")
                    .padding(18)
            } else {
                List(store.messages) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.body)
                        Text(item.createdAt).font(.caption).foregroundStyle(NativeTheme.muted)
                    }
                }
                .listStyle(.plain)
            }
            HStack {
                TextField("Write a message…", text: $message, axis: .vertical).textFieldStyle(.roundedBorder)
                Button("Send") {
                    Task {
                        if await store.sendMessage(message) { message = "" }
                    }
                }
                    .buttonStyle(.borderedProminent)
                    .tint(NativeTheme.forest)
                    .disabled(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(12)
        }
        .background(NativeTheme.bone)
        .navigationTitle("Messages")
        .task { await store.refreshWorkspace() }
    }
}

struct PupWorkspaceView: View {
    @Environment(PupCircleStore.self) private var store
    @State private var showMatch = false

    var body: some View {
        List {
            Section("Requests") {
                if store.bookings.isEmpty {
                    Text("No requests yet.").foregroundStyle(NativeTheme.muted)
                } else {
                    ForEach(store.bookings) { booking in
                        Label("\(booking.requestType.title) request · \(booking.status)", systemImage: "calendar.badge.clock")
                    }
                }
            }
            Section("Notifications") {
                if store.notifications.isEmpty {
                    Text("You are all caught up.").foregroundStyle(NativeTheme.muted)
                } else {
                    ForEach(store.notifications) { notification in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(notification.title).font(.headline)
                            Text(notification.body).font(.subheadline).foregroundStyle(NativeTheme.muted)
                        }
                    }
                }
            }
            Section("Helpful tools") {
                Button("Run Match Advisor") { showMatch = true }
                Text("Match Advisor explains promising matches, concerns, and questions. It does not make adoption or care decisions for you.")
                    .font(.footnote).foregroundStyle(NativeTheme.muted)
            }
        }
        .navigationTitle("Workspace")
        .sheet(isPresented: $showMatch) { PupMatchAdvisorView() }
        .task { await store.refreshWorkspace() }
    }
}

struct PupMatchAdvisorView: View {
    @Environment(PupCircleStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    NativeSectionHeader(title: "Match Advisor", subtitle: "Review the explanation, then contact the owner directly with your questions.")
                    Button("Find matches") { Task { await store.runMatchAdvisor() } }
                        .buttonStyle(.borderedProminent)
                        .tint(NativeTheme.forest)
                    if let result = store.matchResult {
                        Text(result.summary).font(.headline)
                        ForEach(result.matches) { match in
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Match score \(match.score)").font(.headline).foregroundStyle(NativeTheme.teal)
                                ForEach(match.reasons, id: \.self) { Text("- \($0)").font(.subheadline) }
                                if !match.concerns.isEmpty { Text("Confirm: \(match.concerns.joined(separator: " "))").font(.caption).foregroundStyle(NativeTheme.muted) }
                            }
                            .nativeCard()
                        }
                        Text("AI-assisted guidance - informational only").font(.caption).foregroundStyle(NativeTheme.muted)
                    }
                }
                .padding(18)
            }
            .background(NativeTheme.bone)
            .navigationTitle("Advisor")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct PupAccountView: View {
    @Environment(PupCircleStore.self) private var store
    @State private var showDelete = false

    var body: some View {
        Form {
            Section("Profile") {
                Label(store.currentUser?.name ?? "PupCircle member", systemImage: "person.crop.circle.fill")
                Text(store.currentUser?.email ?? "").font(.subheadline).foregroundStyle(NativeTheme.muted)
            }
            Section("Safety and clarity") {
                Text("PupCircle helps people discover and coordinate. Always verify details directly, meet safely, and make your own decisions.")
                    .font(.subheadline).foregroundStyle(NativeTheme.muted)
            }
            if !store.noticeMessage.isEmpty { Text(store.noticeMessage).foregroundStyle(NativeTheme.teal) }
            if !store.errorMessage.isEmpty { Text(store.errorMessage).foregroundStyle(NativeTheme.red) }
            Section {
                Button("Log out") { Task { await store.signOut() } }
                Button("Permanently delete account", role: .destructive) { showDelete = true }
            }
        }
        .navigationTitle("Account")
        .sheet(isPresented: $showDelete) { PupDeleteAccountView() }
    }
}

struct PupDeleteAccountView: View {
    @Environment(PupCircleStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var confirmation = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("This cannot be undone") {
                    Text("Deleting your account removes your profile, listings, saved items, messages, and related records after confirmed success.")
                        .foregroundStyle(NativeTheme.red)
                    TextField("Type DELETE", text: $confirmation)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                }
                Button("Delete my account", role: .destructive) {
                    Task { await store.deleteAccount(); if store.errorMessage.isEmpty { dismiss() } }
                }
                .disabled(confirmation != "DELETE" || store.isBusy)
            }
            .navigationTitle("Delete account")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}

#Preview("PupCircle browse") {
    let store = PupCircleStore(configuration: .preview)
    return PupCircleRootView().environment(store)
}
