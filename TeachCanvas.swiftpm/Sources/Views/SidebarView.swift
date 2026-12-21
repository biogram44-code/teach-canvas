import SwiftUI

/// Collapsible Pages-ONLY sidebar for navigating pages of the currently open notebook.
struct PagesSidebarView: View {
    @EnvironmentObject var store: LibraryStore
    let notebook: NotebookItem

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Pages (\(notebook.pages.count))")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button {
                    store.addPage(to: notebook.id)
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundColor(.indigo)
                }
                .buttonStyle(.plain)
                .help("Add Page")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial)

            Divider()

            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(Array(notebook.pages.enumerated()), id: \.element.id) { idx, page in
                        let isCurrent = (store.currentPage?.id == page.id)
                        Button {
                            store.selectPage(page.id)
                        } label: {
                            VStack(spacing: 6) {
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(page.paperColor.swiftUIColor)
                                    .frame(height: 82)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8)
                                            .stroke(
                                                isCurrent ? Color.indigo : Color.secondary.opacity(0.35),
                                                lineWidth: isCurrent ? 2.5 : 1
                                            )
                                    )
                                    .overlay(
                                        Image(systemName: page.pdfFilename != nil ? "doc.richtext" : page.paperPattern.systemImage)
                                            .font(.title3)
                                            .foregroundColor(page.paperColor.isDark ? .white.opacity(0.8) : .secondary)
                                    )

                                HStack {
                                    Text("Page \(idx + 1)")
                                        .font(.caption.weight(isCurrent ? .bold : .medium))
                                        .foregroundColor(isCurrent ? .indigo : .primary)
                                    Spacer()
                                    Text(page.pdfFilename != nil ? "PDF" : page.paperPattern.title)
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }
                            }
                            .padding(8)
                            .background(
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(isCurrent ? Color.indigo.opacity(0.10) : Color.clear)
                            )
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button {
                                store.duplicatePage(pageID: page.id, in: notebook.id)
                            } label: {
                                Label("Duplicate Page", systemImage: "plus.square.on.square")
                            }

                            if idx > 0 {
                                Button {
                                    store.movePage(pageID: page.id, in: notebook.id, offset: -1)
                                } label: {
                                    Label("Move Up", systemImage: "arrow.up")
                                }
                            }

                            if idx + 1 < notebook.pages.count {
                                Button {
                                    store.movePage(pageID: page.id, in: notebook.id, offset: 1)
                                } label: {
                                    Label("Move Down", systemImage: "arrow.down")
                                }
                            }

                            if notebook.pages.count > 1 {
                                Divider()
                                Button(role: .destructive) {
                                    store.deletePage(pageID: page.id, in: notebook.id)
                                } label: {
                                    Label("Delete Page", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
                .padding(10)
            }
        }
        .frame(width: 176)
        .background(Color(.secondarySystemGroupedBackground))
        .overlay(alignment: .trailing) { Divider() }
    }
}

// EOF: SidebarView.swift (TeachCanvas v1.3.0)
