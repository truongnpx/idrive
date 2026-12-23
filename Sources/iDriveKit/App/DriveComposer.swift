import Foundation
import SwiftUI

@MainActor
public final class DriveComposer: ObservableObject {
    public enum Phase: Equatable {
        case idle
        case authorizing
        case creating
    }

    @Published public var provider: Provider
    @Published public var name: String
    @Published public var rootPath: String
    @Published public var values: [String: String] = [:]
    @Published public var clientID = ""
    @Published public var clientSecret = ""
    @Published public var useCustomClient = false
    @Published public var options: MountOptions
    @Published public var autoMount = true
    @Published public var phase: Phase = .idle
    @Published public var statusText: String?
    @Published public var errorMessage: String?
    @Published public var token: String?

    private let engine: RcloneEngine
    private let existing: Drive?
    private let takenNames: [String]
    private var signInID = 0

    public init(engine: RcloneEngine, settings: AppSettings, provider: Provider? = nil, existing: Drive? = nil, takenNames: [String] = []) {
        self.engine = engine
        self.existing = existing
        self.takenNames = takenNames

        let chosen = existing?.provider ?? provider ?? ProviderCatalog.all[0]
        self.provider = chosen
        self.options = existing?.options ?? MountOptions(
            readOnly: false,
            cacheMode: settings.defaultCacheMode,
            cacheMaxSize: settings.defaultCacheMaxSize,
            dirCacheTime: settings.defaultDirCacheTime,
            bandwidthLimit: settings.defaultBandwidth
        )
        if let existing {
            self.name = existing.name
            self.rootPath = existing.rootPath
            self.autoMount = existing.autoMount
        } else {
            self.name = Self.suggestedName(for: chosen, taken: takenNames)
            self.rootPath = ""
            self.autoMount = true
        }
        self.values = Self.defaultValues(for: chosen)
        // One-click sign-in uses rclone's shared client. Users can optionally
        // enter their own OAuth client under "Use your own OAuth app".
    }

    public var isEditing: Bool { existing != nil }
    public var isBusy: Bool { phase != .idle }
    public var needsSignIn: Bool { provider.isOAuth && token == nil }

    public var customClientReady: Bool {
        guard provider.isOAuth, useCustomClient else { return true }
        return !clientID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !clientSecret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var canSignIn: Bool {
        !isBusy && customClientReady
    }

    public var canSubmit: Bool {
        !isBusy && !name.trimmingCharacters(in: .whitespaces).isEmpty && !needsSignIn && requiredFieldsFilled
    }

    private var requiredFieldsFilled: Bool {
        for field in provider.fields where field.isRequired {
            if (values[field.id] ?? "").trimmingCharacters(in: .whitespaces).isEmpty { return false }
        }
        return true
    }

    public func select(provider newProvider: Provider) {
        guard !isEditing else { return }
        provider = newProvider
        token = nil
        values = Self.defaultValues(for: newProvider)
        useCustomClient = false
        statusText = nil
        errorMessage = nil
        if name.isEmpty || ProviderCatalog.all.contains(where: { $0.name == name }) || takenNames.contains(name) {
            name = Self.suggestedName(for: newProvider, taken: takenNames)
        }
    }

    // MARK: - OAuth

    public func signIn() async {
        guard provider.isOAuth, phase == .idle else { return }
        let customID = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        let customSecret = clientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        if useCustomClient, (customID.isEmpty || customSecret.isEmpty) {
            errorMessage = Localizer.shared.t("Enter both the OAuth Client ID and Client secret.")
            return
        }
        signInID += 1
        let attempt = signInID
        phase = .authorizing
        statusText = Localizer.shared.t("Waiting for browser…")
        errorMessage = nil
        do {
            let token = try await engine.authorize(
                type: provider.rcloneType,
                clientID: useCustomClient ? customID : nil,
                clientSecret: useCustomClient ? customSecret : nil
            ) { line in
                Task { @MainActor in
                    guard self.signInID == attempt, self.phase == .authorizing else { return }
                    if line.lowercased().contains("waiting for code") {
                        self.statusText = Localizer.shared.t("Waiting for browser…")
                    } else if !line.isEmpty {
                        self.statusText = line
                    }
                }
            }
            guard signInID == attempt else { return }
            self.token = token
            self.statusText = Localizer.shared.t("Signed in")
            self.phase = .idle
        } catch {
            // A cancelled or superseded sign-in must not overwrite the state
            // of a newer attempt (or flash an error after the user cancelled).
            guard signInID == attempt else { return }
            self.errorMessage = Localizer.shared.t(error.localizedDescription)
            self.statusText = nil
            self.phase = .idle
        }
    }

    public func cancelSignIn() {
        signInID += 1
        if phase == .authorizing {
            Task { await engine.cancelAuthorize() }
        }
        phase = .idle
        statusText = nil
    }

    public func signOut() {
        token = nil
        statusText = nil
    }

    // MARK: - Submit

    public func submit() async -> Drive? {
        guard !isBusy else { return nil }
        errorMessage = nil

        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedName.isEmpty {
            errorMessage = Localizer.shared.t("Name is required")
            return nil
        }
        if takenNames.contains(where: { $0.localizedCaseInsensitiveCompare(trimmedName) == .orderedSame }) {
            errorMessage = Localizer.shared.t("A drive with this name already exists")
            return nil
        }
        if needsSignIn {
            errorMessage = Localizer.shared.t("Not signed in")
            return nil
        }
        if !requiredFieldsFilled {
            errorMessage = Localizer.shared.t("Credentials")
            return nil
        }

        var params = provider.fixedParams
        for field in provider.fields {
            let value = (values[field.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.isEmpty { params[field.id] = value }
        }
        if provider.isOAuth {
            guard let token else {
                errorMessage = Localizer.shared.t("Not signed in")
                return nil
            }
            if useCustomClient {
                let customID = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
                let customSecret = clientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !customID.isEmpty, !customSecret.isEmpty else {
                    errorMessage = Localizer.shared.t("Enter both the OAuth Client ID and Client secret.")
                    return nil
                }
                params["token"] = token
                params["client_id"] = customID
                params["client_secret"] = customSecret
            } else {
                params["token"] = token
            }
        }

        phase = .creating
        defer { phase = .idle }

        // OneDrive: work out the real drive ID from Microsoft Graph so rclone
        // doesn't auto-select a broken phantom drive and loop forever.
        if provider.id == "onedrive", let token {
            guard let driveID = await OneDriveResolver.resolveDriveID(tokenBlob: token) else {
                errorMessage = Localizer.shared.t(
                    "Could not find your OneDrive. Make sure OneDrive is set up for this Microsoft account and try again."
                )
                return nil
            }
            params["config_driveid"] = driveID
            params["config_drive_ok"] = "true"
        }

        let cleanRoot = rootPath.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))

        if let existing {
            do {
                try await engine.updateRemote(name: existing.remoteName, params: params)
            } catch {
                errorMessage = Localizer.shared.t(error.localizedDescription)
                return nil
            }
            var updated = existing
            updated.name = trimmedName
            updated.rootPath = cleanRoot
            updated.options = options
            updated.autoMount = autoMount
            return updated
        }

        let remoteName = "idrive-\(provider.id)-\(UUID().uuidString.prefix(4).lowercased())"
        do {
            try await engine.createRemote(name: remoteName, type: provider.rcloneType, params: params)
        } catch {
            errorMessage = Localizer.shared.t(error.localizedDescription)
            return nil
        }

        return Drive(
            name: trimmedName,
            providerID: provider.id,
            remoteName: remoteName,
            rootPath: cleanRoot,
            options: options,
            autoMount: autoMount
        )
    }

    // MARK: - Helpers

    static func defaultValues(for provider: Provider) -> [String: String] {
        var values: [String: String] = [:]
        for field in provider.fields {
            values[field.id] = field.defaultValue
        }
        return values
    }

    static func suggestedName(for provider: Provider, taken: [String]) -> String {
        var candidate = provider.name
        var index = 2
        while taken.contains(where: { $0.localizedCaseInsensitiveCompare(candidate) == .orderedSame }) {
            candidate = "\(provider.name) \(index)"
            index += 1
        }
        return candidate
    }
}
