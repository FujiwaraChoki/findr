import AppKit

protocol SearchEngineDelegate: AnyObject {
    func searchEngine(_ engine: SearchEngine, didFindResults results: [FileItem])
    func searchEngineDidStartSearching(_ engine: SearchEngine)
    func searchEngineDidFinishSearching(_ engine: SearchEngine)
}

final class SearchEngine {
    weak var delegate: SearchEngineDelegate?

    private var metadataQuery: NSMetadataQuery?
    private var searchScope: URL?
    private var currentSearchText: String = ""
    private var localFilterWorkItem: DispatchWorkItem?

    // Fast local filter for current directory
    func filterLocally(items: [FileItem], searchText: String) -> [FileItem] {
        guard !searchText.isEmpty else { return items }

        let terms = searchText.lowercased().split(separator: " ")
        return items.filter { item in
            let name = item.name.lowercased()
            return terms.allSatisfy { term in
                // Support fuzzy-ish matching: check if all characters appear in order
                if name.contains(term) { return true }
                return fuzzyMatch(name: name, query: String(term))
            }
        }.sorted { a, b in
            // Exact prefix matches first
            let aPrefix = a.name.lowercased().hasPrefix(searchText.lowercased())
            let bPrefix = b.name.lowercased().hasPrefix(searchText.lowercased())
            if aPrefix != bPrefix { return aPrefix }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }

    // Deep search using Spotlight
    func searchDeep(text: String, in scope: URL) {
        stopSearch()
        guard !text.isEmpty else {
            delegate?.searchEngine(self, didFindResults: [])
            return
        }

        currentSearchText = text
        searchScope = scope
        delegate?.searchEngineDidStartSearching(self)

        let query = NSMetadataQuery()
        query.searchScopes = [scope]
        query.predicate = NSPredicate(
            format: "kMDItemFSName CONTAINS[cd] %@ || kMDItemDisplayName CONTAINS[cd] %@",
            text, text
        )
        query.sortDescriptors = [
            NSSortDescriptor(key: NSMetadataItemFSNameKey, ascending: true,
                             selector: #selector(NSString.localizedStandardCompare(_:)))
        ]
        query.notificationBatchingInterval = 0.1

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(queryDidUpdate(_:)),
            name: .NSMetadataQueryDidUpdate,
            object: query
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(queryDidFinish(_:)),
            name: .NSMetadataQueryDidFinishGathering,
            object: query
        )

        metadataQuery = query
        query.start()
    }

    func stopSearch() {
        metadataQuery?.stop()
        metadataQuery = nil
        localFilterWorkItem?.cancel()
        NotificationCenter.default.removeObserver(self, name: .NSMetadataQueryDidUpdate, object: nil)
        NotificationCenter.default.removeObserver(self, name: .NSMetadataQueryDidFinishGathering, object: nil)
    }

    @objc private func queryDidUpdate(_ notification: Notification) {
        collectResults()
    }

    @objc private func queryDidFinish(_ notification: Notification) {
        collectResults()
        delegate?.searchEngineDidFinishSearching(self)
    }

    private func collectResults() {
        guard let query = metadataQuery else { return }
        query.disableUpdates()

        var items: [FileItem] = []
        for i in 0..<min(query.resultCount, 500) {
            if let result = query.result(at: i) as? NSMetadataItem,
               let path = result.value(forAttribute: NSMetadataItemPathKey) as? String {
                let url = URL(fileURLWithPath: path)
                items.append(FileItem(url: url))
            }
        }

        query.enableUpdates()
        delegate?.searchEngine(self, didFindResults: items)
    }

    private func fuzzyMatch(name: String, query: String) -> Bool {
        var nameIndex = name.startIndex
        var queryIndex = query.startIndex

        while nameIndex < name.endIndex && queryIndex < query.endIndex {
            if name[nameIndex] == query[queryIndex] {
                queryIndex = query.index(after: queryIndex)
            }
            nameIndex = name.index(after: nameIndex)
        }
        return queryIndex == query.endIndex
    }

    deinit {
        stopSearch()
    }
}
