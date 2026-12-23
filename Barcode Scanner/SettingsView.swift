//
//  SettingsView.swift
//  Barcode Scanner
//
//  Created by Georg Meißner on 07.11.25.
//

import SwiftUI

/// Lets the user choose which barcode types the scanner recognises, and links to the About screen.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(ScannerSettings.disabledCodeTypesKey) private var disabledStorage: String = ""

    private var disabled: Set<CodeType> { ScannerSettings.decode(disabledStorage) }

    var body: some View {
        List {
            Section {
                Button("Enable all") { disabledStorage = "" }
                    .disabled(disabled.isEmpty)
                Button("Disable all") { disabledStorage = ScannerSettings.encode(Set(CodeType.allCases)) }
                    .disabled(disabled.count == CodeType.allCases.count)
            } footer: {
                Text("Turning off types you don't need makes scanning faster and avoids false matches.")
            }

            ForEach(CodeType.Category.allCases) { category in
                Section {
                    ForEach(category.codeTypes) { codeType in
                        Toggle(codeType.name, isOn: binding(for: codeType))
                            .disabled(!isSupported(codeType))
                    }
                } header: {
                    Text(category.title)
                } footer: {
                    // Explain greyed-out rows instead of leaving them unexplained.
                    if !category.codeTypes.allSatisfy(isSupported) {
                        Text("Greyed-out types can't be read on this device.")
                    }
                }
            }

            Section {
                NavigationLink("About") { AboutView() }
            }
        }
        .navigationTitle("Barcode types")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // Toggles apply immediately, so there's nothing to confirm: just close.
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { dismiss() }
            }
        }
    }

    private func isSupported(_ codeType: CodeType) -> Bool {
        ScannerSettings.supportedSymbologies.contains(codeType.symbology)
    }

    private func binding(for codeType: CodeType) -> Binding<Bool> {
        Binding(
            get: { !disabled.contains(codeType) },
            set: { isEnabled in
                var updated = disabled
                if isEnabled { updated.remove(codeType) } else { updated.insert(codeType) }
                disabledStorage = ScannerSettings.encode(updated)
            }
        )
    }
}

#Preview {
    NavigationStack {
        SettingsView()
    }
}
