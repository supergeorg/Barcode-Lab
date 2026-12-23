//
//  PrivacyPolicyView.swift
//  Barcode Scanner
//
//  Created by Georg Meißner on 23.12.26.
//

import SwiftUI

/// The privacy policy, built in so it can be read without a network connection.
///
/// App Review requires the policy inside the app as well as on the App Store page
/// (guideline 5.1.1). Keep it in step with `AppStore/web/privacy.html`.
struct PrivacyPolicyView: View {
    var body: some View {
        List {
            Section {
                Text("This app collects no data. It works entirely on your device and never connects to the internet.")
            }
            Section("Scan") {
                Text("Camera images are only used to read codes and are never saved. Scanned content is shown to you and then forgotten.")
            }
            Section("Create") {
                Text("Codes you create leave the app only when you copy, share or save them. The app can add images to Photos but can't see your photo library.")
            }
            Section("Barcode types") {
                Text("Only your choice of barcode types and the last open tab are stored, on your device.")
            }
        }
        .navigationTitle("Privacy policy")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        PrivacyPolicyView()
    }
}
