import AppKit
import SwiftUI

struct ContentView: View {
    @ObservedObject var vm: DownloaderViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Clean top bar: Paste Link + manual URL entry
            HStack(spacing: 10) {
                Button {
                    vm.pasteLinkFromClipboard(addToList: true)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "play.rectangle.fill")
                        Text("Paste Link")
                            .fontWeight(.semibold)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color(red: 0.14, green: 0.63, blue: 0.03))
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .help("Paste Link from Clipboard")

                TextField("Or paste YouTube link here", text: $vm.urlText)
                    .textFieldStyle(.roundedBorder)

                Button("Add Link") { vm.addLink() }

                Button("Clear Completed") { vm.clearCompleted() }
            }

            // Per-video rows with title, smaller URL, individual dropdowns, and Download button
            List(vm.items) { job in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .center, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(job.displayTitle)
                                .font(.callout.weight(.medium))
                                .lineLimit(1)
                                .truncationMode(.tail)

                            Text(job.url)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        Spacer()

                        if job.status == .running || job.status == .queued {
                            Button("Cancel") { vm.cancelJob(id: job.id) }
                        } else {
                            Button("Download") { vm.startDownload(for: job.id) }
                                .buttonStyle(.borderedProminent)
                                .tint(Color(red: 0.14, green: 0.63, blue: 0.03))
                        }

                        Button(role: .destructive) {
                            vm.removeJob(id: job.id)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                    }

                    // Individual row controls: Download, Quality, For, Save to
                    HStack(spacing: 14) {
                        HStack(spacing: 4) {
                            Text("Download").font(.caption).foregroundStyle(.secondary)
                            Picker("", selection: Binding(
                                get: { job.kind },
                                set: { v in vm.updateJob(job.id) { $0.kind = v } }
                            )) {
                                ForEach(DownloadKind.allCases) { Text($0.rawValue).tag($0) }
                            }
                            .pickerStyle(.menu)
                            .labelsHidden()
                            .frame(width: 90)
                        }

                        HStack(spacing: 4) {
                            Text("Quality").font(.caption).foregroundStyle(.secondary)
                            Picker("", selection: Binding(
                                get: { job.quality },
                                set: { v in vm.updateJob(job.id) { $0.quality = v } }
                            )) {
                                ForEach(QualityPreset.allCases) { Text($0.rawValue).tag($0) }
                            }
                            .pickerStyle(.menu)
                            .labelsHidden()
                            .frame(width: 96)
                        }

                        HStack(spacing: 4) {
                            Text("For").font(.caption).foregroundStyle(.secondary)
                            Picker("", selection: Binding(
                                get: { job.target },
                                set: { v in vm.updateJob(job.id) { $0.target = v } }
                            )) {
                                ForEach(TargetPreset.allCases) { Text($0.rawValue).tag($0) }
                            }
                            .pickerStyle(.menu)
                            .labelsHidden()
                            .frame(width: 124)
                        }

                        HStack(spacing: 4) {
                            Text("Save to").font(.caption).foregroundStyle(.secondary)
                            Picker("", selection: Binding(
                                get: { job.saveTo },
                                set: { dest in
                                    if dest == .custom {
                                        let panel = NSOpenPanel()
                                        panel.canChooseDirectories = true
                                        panel.canChooseFiles = false
                                        panel.allowsMultipleSelection = false
                                        panel.prompt = "Select Folder"
                                        if panel.runModal() == .OK, let picked = panel.url {
                                            vm.updateJob(job.id) {
                                                $0.customFolderURL = picked
                                                $0.saveTo = .custom
                                            }
                                            vm.statusText = "Saving to \(picked.path)"
                                        }
                                    } else {
                                        vm.updateJob(job.id) { $0.saveTo = dest }
                                    }
                                }
                            )) {
                                ForEach(SaveDestination.allCases) { Text($0.rawValue).tag($0) }
                            }
                            .pickerStyle(.menu)
                            .labelsHidden()
                            .frame(width: 120)
                        }

                        Spacer()
                    }
                    .disabled(job.status == .running || job.status == .queued)

                    if job.status == .running || job.status == .queued || job.progress > 0 {
                        ProgressView(value: job.progress)
                    }

                    HStack {
                        Text(job.statusText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if let out = job.outputURL {
                            Button("Finder") { vm.reveal(out) }
                            if out.pathExtension.lowercased() != "wav" {
                                Button("Final Cut Pro") { vm.openInFCP(out) }
                            }
                        }
                    }
                }
                .padding(.vertical, 6)
            }

            Text(vm.statusText)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(minWidth: 880, minHeight: 480)
    }
}