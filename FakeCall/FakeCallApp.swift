//
//  FakeCallApp.swift
//  FakeCall
//
//  Created by Itsuki on 2026/12/27.
//

import SwiftUI

@main
struct FakeCallApp: App {
    let simulator = CallSimulator()
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(simulator)
        }
    }
}
