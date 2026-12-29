//
//  ContentView.swift
//  FakeCall
//
//  Created by Itsuki on 2026/12/27.
//

import CallKit
import SwiftUI

struct ContentView: View {
    @Environment(CallSimulator.self) private var simulator

    @State private var handle: String = "itsuki@example.com"
    @State private var useCustomCallerName: Bool = false
    @State private var type: CXHandle.HandleType = .generic
    @State private var callerName: String = "itsuki"
    @State private var delay: Int = 0

    @State private var result: Result<String, Error>? = nil

    var body: some View {
        NavigationStack {
            List {
                Section("From") {
                    HStack {
                        Text("Handle")
                        TextField("", text: $handle)
                            .multilineTextAlignment(.trailing)
                    }

                    HStack {
                        Text("Type")
                        Picker("", selection: $type) {
                            Text("Generic")
                                .tag(CXHandle.HandleType.generic)
                            Text("Phone")
                                .tag(CXHandle.HandleType.phoneNumber)
                            Text("Email")
                                .tag(CXHandle.HandleType.emailAddress)
                        }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    }

                    Toggle("Custom Name", isOn: $useCustomCallerName)
                    if useCustomCallerName {
                        HStack {
                            Text("Name")
                            TextField("", text: $callerName)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                }

                Section {
                    HStack {
                        Text("Delay \(delay) sec")
                        Stepper("", value: $delay, in: 0...100)
                            .labelsHidden()
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }

                Section {
                    Button {
                        Task {
                            do {
                                try await simulator.simulateIncomingCall(
                                    handle: self.handle,
                                    type: self.type,
                                    callerName: self.useCustomCallerName
                                        ? self.callerName : nil,
                                    delay: delay,
                                    onError: { self.handleError($0) }
                                )
                                self.result = .success(
                                    delay > 0
                                        ? "Call scheduled" : "Simulate call now"
                                )

                            } catch {
                                handleError(error)
                            }
                        }
                    } label: {
                        Text("Simulate Call")
                            .fontWeight(.medium)
                            .padding(.vertical, 8)
                    }
                    .disabled(handle.isEmpty)
                    .buttonSizing(.flexible)
                    .listRowBackground(Color.clear)
                    .listRowInsets(.all, 0)
                    .buttonStyle(.glassProminent)

                    if let result {
                        Group {
                            switch result {
                            case .success(let message):
                                Text(message)
                                    .foregroundStyle(.green)
                            case .failure(let error):
                                Text(error.localizedDescription)
                                    .foregroundStyle(.red)
                            }
                        }
                        .font(.subheadline)
                        .listRowBackground(Color.clear)
                        .listRowInsets(.all, 0)
                        .task {
                            try? await Task.sleep(for: .seconds(3))
                            self.result = nil
                        }
                        .listSectionMargins(.all, 0)
                    }

                }
            }
            .navigationTitle("Fake Incoming Call")
            .toolbarTitleDisplayMode(.inlineLarge)
        }
    }

    nonisolated private func handleError(_ error: Error) {
        Task { @MainActor in
            self.result = .failure(error)
        }

        /// CallKit generic errors.
        ///
        /// NOTE:
        /// If VoIP background mode is not added,
        /// `provider.reportNewIncomingCall` will fail with `unknownError` instead of `missingVoIPBackgroundMode`
        if let error = error as? CXError {
            print("CXError")
            switch error.code {
            case .unknownError:
                print("unknownError")
            case .unentitled:
                print("unentitled")
            case .invalidArgument:
                print("invalidArgument")
            case .missingVoIPBackgroundMode:
                print("missingVoIPBackgroundMode")
            @unknown default:
                print("unknown")
            }
            return
        }

        /// errors that occur during incoming calls.
        if let error = error as? CXErrorCodeIncomingCallError {
            print("CXErrorCodeIncomingCallError")
            switch error.code {
            case .unknown:
                print("unknown")
            case .unentitled:
                print("unentitled")
            case .callUUIDAlreadyExists:
                print("callUUIDAlreadyExists")
            case .filteredByDoNotDisturb:
                print("filteredByDoNotDisturb")
            case .filteredByBlockList:
                print("filteredByBlockList")
            case .filteredDuringRestrictedSharingMode:
                print("filteredDuringRestrictedSharingMode")
            case .callIsProtected:
                print("callIsProtected")
            case .filteredBySensitiveParticipants:
                print("filteredBySensitiveParticipants")
            @unknown default:
                print("unknown")
            }
            return
        }

        /// Errors that can occur when reporting new, incoming VoIP calls.
        if let error = error as? CXErrorCodeNotificationServiceExtensionError {
            print("CXErrorCodeNotificationServiceExtensionError")
            switch error.code {
            case .unknown:
                print("unknown")
            case .invalidClientProcess:
                print("invalidClientProcess")
            case .missingNotificationFilteringEntitlement:
                print("missingNotificationFilteringEntitlement")
            @unknown default:
                print("unknown")
            }
            return
        }

        print("Other error: ", error)
    }
}

@Observable
class CallSimulator: NSObject {
    /// Provider configuration specifying CallKit capabilities
    static private let providerConfiguration: CXProviderConfiguration = {
        let providerConfiguration = CXProviderConfiguration()

        // Prevents multiple calls from being grouped.
        providerConfiguration.maximumCallsPerCallGroup = 1
        providerConfiguration.maximumCallGroups = 1

        providerConfiguration.supportsVideo = false

        providerConfiguration.supportedHandleTypes = [
            .phoneNumber, .emailAddress, .generic,
        ]

        providerConfiguration.ringtoneSound = "Ringtone.aif"

        /// Precent fake calls showing up in system’s Recents list
        providerConfiguration.includesCallsInRecents = false

        if let iconMaskImage = UIImage(systemName: "heart.fill") {
            providerConfiguration.iconTemplateImageData =
                iconMaskImage.pngData()
        }

        return providerConfiguration
    }()

    /// CXProvider: responsible for reporting out-of-band notifications that occur to the system.
    /// A VoIP app should create **ONLY** one instance of CXProvider and store it for use globally.
    private let provider: CXProvider = CXProvider(
        configuration: providerConfiguration
    )

    override init() {
        super.init()
        provider.setDelegate(self, queue: nil)
    }

    /// NOTE:
    /// The delay here is implemented using `Task.sleep`.
    /// However, if the call should be simulated even when the app is killed,
    /// consider using silent local push notifications as the trigger for calling `simulateIncomingCall` instead.
    /// https://levelup.gitconnected.com/swiftui-local-push-notifications-486e1918e0cc
    func simulateIncomingCall(
        handle: String,
        type: CXHandle.HandleType,
        callerName: String?,
        delay: Int,
        onError: @Sendable @escaping (Error) -> Void
    ) async throws {
        let call: @Sendable () async throws -> Void =
            {
                try await self.simulateIncomingCall(
                    handle: handle,
                    type: type,
                    callerName: callerName
                )
            }

        if delay <= 0 {
            try await call()
            return
        }

        Task.detached(priority: .background) { [onError, call] in
            do {
                try await Task.sleep(for: .seconds(delay))
                try await call()
            } catch {
                onError(error)
            }
        }
    }

    /// Use CXProvider to report the incoming call to the system.
    /// This is the key to show the Native Incoming Call UI.
    func simulateIncomingCall(
        handle: String,
        type: CXHandle.HandleType,
        callerName: String?
    ) async throws {

        /// Construct a CXCallUpdate describing the incoming call we want to simulate.
        let update = CXCallUpdate()
        update.remoteHandle = CXHandle(type: type, value: handle)

        /// The localized name of the caller.
        /// By default, the system automatically provides a localized caller name
        /// using information like the user’s contacts based on the supplied handle.
        update.localizedCallerName = callerName

        update.hasVideo = false
        update.supportsDTMF = false
        update.supportsHolding = false
        update.supportsGrouping = false
        update.supportsUngrouping = false

        /// Report the incoming call to the system
        ///
        /// Note:
        /// If VoIP background mode is not added,
        /// the function will fail with `unknownError` instead of `missingVoIPBackgroundMode`
        try await provider.reportNewIncomingCall(with: UUID(), update: update)
    }
}

// MARK: - CXProviderDelegate implementation
/// NOTE:
/// Providing a custom CXProviderDelegate is **NOT** required to simulate fake calls (show system incoming call UI).
/// However, without the `perform: CXAnswerCallAction` and `perform: CXEndCallAction` implemented,
/// we will see a fairly long hang when trying to connect / end the call
/// (and then fail, but since it doesn't effect the goal: show the fake UI itself, I grouped it as not- required.).
extension CallSimulator: CXProviderDelegate {
    func providerDidReset(_ provider: CXProvider) {}

    func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        action.fulfill()
    }

    func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        action.fulfill()
    }
}
