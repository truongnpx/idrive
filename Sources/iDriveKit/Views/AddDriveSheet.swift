import SwiftUI

public struct AddDriveSheet: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var loc: Localizer
    @Environment(\.dismiss) private var dismiss

    @StateObject private var composer: DriveComposer
    @UIState private var showAdvanced = false
    @UIState private var showCustomClient = false
    private let existing: Drive?

    public init(engine: RcloneEngine, settings: AppSettings, existing: Drive? = nil, takenNames: [String] = []) {
        self.existing = existing
        let otherNames = takenNames.filter { name in
            guard let existing else { return true }
            return name.localizedCaseInsensitiveCompare(existing.name) != .orderedSame
        }
        _composer = StateObject(wrappedValue: DriveComposer(
            engine: engine,
            settings: settings,
            provider: existing?.provider,
            existing: existing,
            takenNames: otherNames
        ))
    }

    public var body: some View {
        VStack(spacing: 0) {
            header
            Divider().opacity(0.5)
            HStack(spacing: 0) {
                if existing == nil {
                    providerList
                        .frame(width: 236)
                    Divider().opacity(0.5)
                }
                form
            }
            Divider().opacity(0.5)
            footer
        }
        .frame(width: existing == nil ? 860 : 620, height: 620)
        .interactiveDismissDisabled(composer.isBusy)
        .onDisappear {
            // Closing the sheet must always stop the OAuth helper; otherwise
            // it keeps holding rclone's sign-in port (53682) and blocks any
            // later sign-in (including Google Drive).
            composer.cancelSignIn()
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            ProviderGlyph(provider: composer.provider, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(existing == nil ? loc.t("Add Drive") : loc.t("Edit"))
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                Text("\(composer.provider.name) · \(loc.t(composer.provider.tagline))")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !model.engineReady {
                Pill(loc.t("Engine missing"), tint: Theme.danger, symbol: "exclamationmark.triangle.fill")
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var providerList: some View {
        ScrollView {
            VStack(spacing: 4) {
                ForEach(ProviderCatalog.all) { provider in
                    Button {
                        composer.select(provider: provider)
                    } label: {
                        HStack(spacing: 9) {
                            ProviderGlyph(provider: provider, size: 24)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(provider.name)
                                    .font(.system(size: 12, weight: .medium))
                                Text(loc.t(provider.tagline))
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            if composer.provider.id == provider.id {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Theme.accent)
                                    .font(.system(size: 12))
                            }
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(composer.provider.id == provider.id ? Theme.accent.opacity(0.12) : Color.clear)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(10)
        }
        .background(Color.primary.opacity(0.02))
    }

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                field(title: loc.t("Drive name")) {
                    TextField(loc.t("Give this drive a name"), text: $composer.name)
                        .textFieldStyle(.roundedBorder)
                }

                field(title: loc.t("Remote folder")) {
                    TextField("/", text: $composer.rootPath)
                        .textFieldStyle(.roundedBorder)
                    Text(loc.t("Optional. Mount only a subfolder of this drive."))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }

                accountSection

                DisclosureGroup(isExpanded: $showAdvanced) {
                    VStack(alignment: .leading, spacing: 12) {
                        Picker(loc.t("Cache mode"), selection: $composer.options.cacheMode) {
                            ForEach(CacheMode.allCases) { mode in
                                Text(loc.t(mode.title)).tag(mode)
                            }
                        }
                        Text(loc.t(composer.options.cacheMode.explanation))
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                        HStack(spacing: 12) {
                            field(title: loc.t("Cache size limit")) {
                                TextField("10G", text: $composer.options.cacheMaxSize)
                                    .textFieldStyle(.roundedBorder)
                            }
                            field(title: loc.t("Bandwidth limit")) {
                                TextField("e.g. 10M", text: $composer.options.bandwidthLimit)
                                    .textFieldStyle(.roundedBorder)
                            }
                        }
                        Toggle(loc.t("Read-only"), isOn: $composer.options.readOnly)
                        Toggle(loc.t("Auto-mount at launch"), isOn: $composer.autoMount)
                    }
                    .padding(.top, 10)
                } label: {
                    Label(loc.t("Advanced options"), systemImage: "slider.horizontal.3")
                        .font(.system(size: 12, weight: .medium))
                }

                if let error = composer.errorMessage {
                    Text(error)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(20)
        }
    }

    @ViewBuilder
    private var accountSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(loc.t("Connect account"))

            if composer.provider.isOAuth {
                HStack(spacing: 10) {
                    if composer.token != nil {
                        Label(loc.t("Signed in"), systemImage: "checkmark.seal.fill")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Theme.success)
                        Spacer()
                        Button(loc.t("Sign out")) { composer.signOut() }
                            .buttonStyle(.borderless)
                    } else if composer.phase == .authorizing {
                        ProgressView().controlSize(.small)
                        Text(composer.statusText ?? loc.t("Waiting for browser…"))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                        Spacer()
                        Button(loc.t("Cancel")) { composer.cancelSignIn() }
                            .buttonStyle(.borderless)
                    } else {
                        Button {
                            Task { await composer.signIn() }
                        } label: {
                            Label(loc.t("Sign in with %@", composer.provider.name), systemImage: "person.crop.circle.badge.checkmark")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.accent)
                        .disabled(!composer.canSignIn)
                        Spacer()
                    }
                }

                if let status = composer.statusText, composer.phase != .authorizing, composer.token == nil {
                    Text(status)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                if composer.provider.id == "drive" {
                    googleOAuthClientSection
                } else if case .oauth(let allowsCustom) = composer.provider.auth, allowsCustom {
                    DisclosureGroup(isExpanded: $showCustomClient) {
                        VStack(alignment: .leading, spacing: 8) {
                            Toggle(loc.t("Use my own OAuth client (optional)"), isOn: $composer.useCustomClient)
                                .font(.system(size: 11))
                            if composer.useCustomClient {
                                TextField(loc.t("Client ID"), text: $composer.clientID)
                                    .textFieldStyle(.roundedBorder)
                                SecureField(loc.t("Client secret"), text: $composer.clientSecret)
                                    .textFieldStyle(.roundedBorder)
                            }
                        }
                        .padding(.top, 6)
                    } label: {
                        Text(loc.t("Use your own OAuth app (optional)"))
                            .font(.system(size: 11))
                    }
                }
            } else {
                ForEach(composer.provider.fields) { field in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 4) {
                            Text(field.label)
                                .font(.system(size: 11, weight: .medium))
                            if field.isRequired {
                                Text("*").foregroundStyle(Theme.danger).font(.system(size: 11))
                            }
                        }
                        if field.isSecret {
                            SecureField(field.placeholder.isEmpty ? field.label : field.placeholder, text: binding(for: field))
                                .textFieldStyle(.roundedBorder)
                        } else {
                            TextField(field.placeholder.isEmpty ? field.label : field.placeholder, text: binding(for: field))
                                .textFieldStyle(.roundedBorder)
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.03))
        )
    }

    private var googleOAuthClientSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.warning)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 4) {
                    Text(loc.t("Google limits sign-ins through rclone's shared client. Use your own free Google Cloud OAuth client (Desktop app)."))
                        .font(.system(size: 11, weight: .medium))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(loc.t("1. Enable the Google Drive API in Google Cloud Console.\n2. Configure the OAuth consent screen (External) and add yourself as a test user or publish the app.\n3. Create an OAuth client ID → Desktop app, then paste the Client ID and secret below."))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Link(destination: URL(string: "https://console.cloud.google.com/apis/credentials")!) {
                        Label(loc.t("Open Google Cloud Console"), systemImage: "arrow.up.right.square")
                            .font(.system(size: 11, weight: .medium))
                    }
                }
            }

            Toggle(loc.t("Use my own OAuth client"), isOn: $composer.useCustomClient)
                .font(.system(size: 11, weight: .medium))

            if composer.useCustomClient {
                TextField(loc.t("Client ID"), text: $composer.clientID)
                    .textFieldStyle(.roundedBorder)
                SecureField(loc.t("Client secret"), text: $composer.clientSecret)
                    .textFieldStyle(.roundedBorder)
                if !composer.customClientReady {
                    Text(loc.t("Enter both the Client ID and Client secret to sign in."))
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.warning)
                }
            } else {
                Text(loc.t("The shared client may fail with “This app has reached its sign-in rate limit”."))
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.warning)
            }
        }
        .padding(11)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.warning.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Theme.warning.opacity(0.25), lineWidth: 1)
        )
    }

    private func binding(for field: ProviderField) -> Binding<String> {
        Binding(
            get: { composer.values[field.id] ?? "" },
            set: { composer.values[field.id] = $0 }
        )
    }

    private func field<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
            content()
        }
    }

    private var footer: some View {
        HStack {
            if composer.phase == .creating {
                ProgressView().controlSize(.small)
                Text(loc.t("Creating…"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(loc.t("Cancel")) {
                composer.cancelSignIn()
                dismiss()
            }
            .keyboardShortcut(.cancelAction)
            Button(existing == nil ? loc.t("Create drive") : loc.t("Save")) {
                Task { await submit() }
            }
            .keyboardShortcut(.defaultAction)
            .buttonStyle(.borderedProminent)
            .tint(Theme.accent)
            .disabled(!composer.canSubmit)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private func submit() async {
        guard let result = await composer.submit() else { return }
        if existing != nil {
            model.update(result)
            if model.state(result.id).isMounted {
                Task {
                    await model.unmount(result.id)
                    await model.mount(result.id, silent: true)
                }
            }
        } else {
            model.add(result)
            model.route = .drive(result.id)
            if result.autoMount {
                Task { await model.mount(result.id) }
            }
        }
        dismiss()
    }
}
