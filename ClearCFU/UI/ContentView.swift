import SwiftUI

struct ContentView: View {
    @StateObject private var vm = CFUViewModel()
    @State private var showLogs = false
    @State private var showSQLiteConfirm = false
    @State private var showRespringConfirm = false

    var body: some View {
        NavigationView {
            List {
                if let banner = vm.statusBanner {
                    Section {
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                            Text(banner)
                                .font(.footnote)
                            Spacer()
                            Button(action: { vm.statusBanner = nil }) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.secondary)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                        .padding(.vertical, 2)
                    }
                }

                Section(
                    header: Text(NSLocalizedString("section.pending_items", comment: "")),
                    footer: Text(NSLocalizedString("section.pending_footer", comment: ""))
                ) {
                    if vm.isLoading && vm.items.isEmpty {
                        HStack {
                            ProgressView()
                            Text(NSLocalizedString("status.loading", comment: ""))
                                .foregroundColor(.secondary)
                                .padding(.leading, 8)
                        }
                    } else if vm.items.isEmpty {
                        HStack(spacing: 10) {
                            Image(systemName: "sparkles")
                                .foregroundColor(.green)
                            Text(NSLocalizedString("status.no_items", comment: ""))
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 6)
                    } else {
                        ForEach(vm.items) { item in
                            FollowUpRow(item: item)
                        }
                        .onDelete(perform: vm.deleteItems)
                    }
                }

                Section(header: Text(NSLocalizedString("section.quick_actions", comment: ""))) {
                    Button(action: { vm.clearAllViaXPC() }) {
                        Label(NSLocalizedString("action.clear_all_xpc", comment: ""), systemImage: "trash.fill")
                            .foregroundColor(vm.items.isEmpty ? .secondary : .red)
                    }
                    .disabled(vm.items.isEmpty || vm.isLoading)

                    Button(action: { vm.clearOTABadge() }) {
                        HStack {
                            Label(NSLocalizedString("action.clear_ota_badge", comment: ""), systemImage: "app.badge")
                                .foregroundColor(.primary)
                            Spacer()
                            if vm.otaBadged {
                                Text(NSLocalizedString("badge.active", comment: ""))
                                    .font(.caption2)
                                    .fontWeight(.semibold)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.red.opacity(0.15))
                                    .foregroundColor(.red)
                                    .cornerRadius(6)
                            }
                        }
                    }

                    Button(action: { showSQLiteConfirm = true }) {
                        Label(NSLocalizedString("action.force_sqlite", comment: ""), systemImage: "cylinder.split.1x2.fill")
                            .foregroundColor(.orange)
                    }
                    .alert(isPresented: $showSQLiteConfirm) {
                        Alert(
                            title: Text(NSLocalizedString("alert.sqlite_title", comment: "")),
                            message: Text(NSLocalizedString("alert.sqlite_message", comment: "")),
                            primaryButton: .destructive(Text(NSLocalizedString("action.confirm_clear", comment: ""))) {
                                vm.forceClearSQLite()
                            },
                            secondaryButton: .cancel()
                        )
                    }
                }

                Section(
                    header: Text(NSLocalizedString("section.system", comment: "")),
                    footer: Text(NSLocalizedString("section.system_footer", comment: ""))
                ) {
                    Button(action: { vm.restartSettings() }) {
                        Label(NSLocalizedString("action.restart_settings", comment: ""), systemImage: "arrow.clockwise.circle")
                    }

                    Button(action: { showRespringConfirm = true }) {
                        Label(NSLocalizedString("action.respring", comment: ""), systemImage: "power")
                            .foregroundColor(.primary)
                    }
                    .alert(isPresented: $showRespringConfirm) {
                        Alert(
                            title: Text(NSLocalizedString("alert.respring_title", comment: "")),
                            message: Text(NSLocalizedString("alert.respring_message", comment: "")),
                            primaryButton: .destructive(Text(NSLocalizedString("action.respring", comment: ""))) {
                                vm.respring()
                            },
                            secondaryButton: .cancel()
                        )
                    }
                }
            }
            .listStyle(InsetGroupedListStyle())
            .navigationTitle("ClearCFU")
            .navigationBarItems(
                leading: Button(action: { showLogs = true }) {
                    Image(systemName: "doc.text.magnifyingglass")
                },
                trailing: Button(action: { vm.refresh() }) {
                    Image(systemName: "arrow.clockwise")
                }
            )
            .sheet(isPresented: $showLogs) {
                DiagnosticLogView(vm: vm)
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}

struct FollowUpRow: View {
    let item: FollowUpItem

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: item.categoryIcon)
                .font(.title3)
                .foregroundColor(item.categoryColor)
                .frame(width: 28, height: 28)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(item.title)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                    Spacer()
                    Text(item.source)
                        .font(.caption2)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.secondary.opacity(0.15))
                        .cornerRadius(4)
                }

                if !item.informativeText.isEmpty {
                    Text(item.informativeText)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(3)
                }

                if !item.clientIdentifier.isEmpty {
                    Text(item.clientIdentifier)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

struct DiagnosticLogView: View {
    @ObservedObject var vm: CFUViewModel
    @Environment(\.presentationMode) var presentationMode

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    if vm.logs.isEmpty {
                        Text(NSLocalizedString("logs.empty", comment: ""))
                            .foregroundColor(.secondary)
                            .padding()
                    } else {
                        ForEach(Array(vm.logs.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.system(size: 12, design: .monospaced))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding()
            }
            .navigationTitle(NSLocalizedString("logs.title", comment: ""))
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(
                leading: Button(NSLocalizedString("logs.clear", comment: "")) {
                    vm.clearLogs()
                },
                trailing: Button(NSLocalizedString("action.done", comment: "")) {
                    presentationMode.wrappedValue.dismiss()
                }
            )
        }
    }
}
