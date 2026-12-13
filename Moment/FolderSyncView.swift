import SwiftUI
import UniformTypeIdentifiers

struct FolderSyncView: View {
    @EnvironmentObject private var store: EventStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var sync: FolderSync
    @State private var choosingFolder = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label("Синхронизация через «Файлы»", systemImage: "folder.badge.gearshape")
                        .font(.headline)
                    Text("Создайте отдельную папку в iCloud Drive и выберите её на каждом устройстве. Moment проверяет изменения при открытии приложения и после сохранения.")
                    Text("В папку попадут все события, включая заметки и фотографии. Изменения и удаления переносятся между устройствами. При двух правках сохраняется последняя.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if let folder = sync.folder {
                    Section {
                        LabeledContent("Папка", value: folder.name)
                        if let date = sync.lastExchange {
                            LabeledContent("Последняя проверка", value: date.formatted(date: .abbreviated, time: .standard))
                        }
                        if sync.working {
                            ProgressView("Обновление событий…")
                        } else {
                            Button("Синхронизировать сейчас") { sync.schedule(store: store) }
                        }
                    } footer: {
                        Text("Скорость передачи файлов зависит от iCloud Drive. Главное событие выбирается отдельно на каждом устройстве.")
                    }
                }
                if let message = sync.message {
                    Section {
                        Label("Не удалось синхронизировать", systemImage: "exclamationmark.icloud")
                            .foregroundStyle(.orange)
                        Text(message).font(.footnote)
                    }
                }
                Section {
                    Button(sync.folder == nil ? "Выбрать папку" : "Выбрать другую папку") {
                        choosingFolder = true
                    }
                    if sync.folder != nil {
                        Button("Отключить на этом устройстве", role: .destructive) { sync.disconnect() }
                    }
                } footer: {
                    if sync.folder != nil {
                        Text("После отключения события и файлы в папке сохранятся.")
                    }
                }
                .disabled(sync.working)
            }
            .navigationTitle("Синхронизация")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } }
            }
            .fileImporter(isPresented: $choosingFolder, allowedContentTypes: [.folder]) { result in
                switch result {
                case .success(let url): sync.connect(to: url, store: store)
                case .failure(let error): sync.message = error.localizedDescription
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
