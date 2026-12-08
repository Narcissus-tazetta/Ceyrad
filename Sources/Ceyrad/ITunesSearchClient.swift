import Foundation

/// iTunes Search API（認証不要）でCatalog URLとアートワークURLを解決する。
/// MusicKitと違いApple Developer Program加入が不要で、1リクエストで
/// 曲/アーティスト/アルバムURL + アートワークが全て取れる。
final class ITunesSearchClient {
    private struct SearchResponse: Decodable {
        let results: [SearchResult]
    }

    struct SearchResult: Decodable {
        let trackName: String?
        let artistName: String?
        let collectionName: String?
        let trackViewUrl: String?
        let artistViewUrl: String?
        let collectionViewUrl: String?
        let artworkUrl100: String?
    }

    /// 1曲ぶんの検索。ストアを順に引き直すあいだ持ち回る。
    private struct Query {
        let key: String
        let name: String
        let artist: String
        let album: String
        let generation: Int
        let source: MusicSource
    }

    private struct PendingSearch {
        let query: Query
        let storefronts: ArraySlice<String>
        let completion: (CatalogOutcome) -> Void
    }

    private let queue = DispatchQueue(label: "itunes-search")
    // 見つからなかった結果（ローカル取り込み曲など）もキャッシュして再検索の連発を防ぐ
    private var cache: [String: CatalogInfo?] = [:]
    private var cacheOrder: [String] = []
    private let cacheCapacity = 300
    // 非公式に約20req/分の制限があるため、最低間隔を空ける
    private var nextAllowedRequest = Date.distantPast
    private let minRequestInterval: TimeInterval
    // 別の再生元の検索を捨てると、その再生元には「照会済み」だけが残る。
    private var pendingSearches: [PendingSearch] = []
    private var scheduledSearch: DispatchWorkItem?
    private var searchGeneration: [MusicSource: Int] = [:]
    private let session: URLSession

    init(session: URLSession? = nil, minRequestInterval: TimeInterval = 3.0) {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 15
        // 結果は自前の `cache` に持つ。URLCache は同じ応答の本体（1件約15KB）を重ねてメモリに抱え続けるだけなので使わない。
        config.urlCache = nil
        self.session = session ?? URLSession(configuration: config)
        self.minRequestInterval = minRequestInterval
    }

    /// カタログを引く。completionはメインスレッド。
    ///
    /// 結果は`CatalogOutcome`で返す。「見つからなかった」（ローカル取り込み曲など）は
    /// 確定した答えなので呼び出し側は訊き直さないが、「訊けなかった」（オフライン等）は
    /// 答えではないので再試行に値する——この2つを`nil`ひとつに潰すと、一時的な回線断が
    /// その曲のアートワークを永久に失わせることになる。
    ///
    /// `fallbackStorefronts` は、地域のストアで見つからないときに続けて引くストア。曲名・アーティスト名は
    /// ストアごとの表記（`Curtain Call`/`Yuuri` と `カーテンコール`/`優里` など）でしか一致しないので、
    /// 再生元の表記が地域のストアと違いうるとき（YouTube Music）だけ渡す。
    func resolve(
        name: String, artist: String, album: String, source: MusicSource = .appleMusic,
        fallbackStorefronts: [String] = [],
        completion: @escaping (CatalogOutcome) -> Void
    ) {
        let region = Locale.current.region?.identifier ?? "US"
        let storefronts = ([region] + fallbackStorefronts).reduce(into: [String]()) {
            if !$0.contains($1) { $0.append($1) }
        }
        let key = ([name, artist, album] + [storefronts.joined(separator: ",")])
            .joined(separator: "\u{1F}").lowercased()
        queue.async { [weak self] in
            guard let self else { return }
            self.searchGeneration[source, default: 0] += 1
            let generation = self.searchGeneration[source]!
            self.pendingSearches.removeAll { $0.query.source == source }
            if let cached = self.cache[key] {
                let outcome = cached.map(CatalogOutcome.found) ?? .missing
                DispatchQueue.main.async { completion(outcome) }
                return
            }
            self.enqueue(
                Query(
                    key: key, name: name, artist: artist, album: album,
                    generation: generation, source: source),
                storefronts: storefronts[...], completion: completion)
        }
    }

    private func enqueue(
        _ query: Query, storefronts: ArraySlice<String>,
        completion: @escaping (CatalogOutcome) -> Void
    ) {
        pendingSearches.append(PendingSearch(query: query, storefronts: storefronts, completion: completion))
        scheduleNextSearch()
    }

    private func scheduleNextSearch() {
        guard scheduledSearch == nil, !pendingSearches.isEmpty else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.scheduledSearch = nil
            guard !self.pendingSearches.isEmpty else { return }
            let pending = self.pendingSearches.removeFirst()
            self.performSearch(pending.query, storefronts: pending.storefronts, completion: pending.completion)
            self.scheduleNextSearch()
        }
        scheduledSearch = work
        queue.asyncAfter(deadline: .now() + max(0, nextAllowedRequest.timeIntervalSinceNow), execute: work)
    }

    private func performSearch(
        _ query: Query, storefronts: ArraySlice<String>,
        completion: @escaping (CatalogOutcome) -> Void
    ) {
        let (key, name, artist, album) = (query.key, query.name, query.artist, query.album)
        guard let storefront = storefronts.first else { return }
        nextAllowedRequest = Date().addingTimeInterval(minRequestInterval)
        var components = URLComponents(string: "https://itunes.apple.com/search")!
        components.queryItems = [
            // ローカルのfeat.表記がカタログと違ってもヒットしやすいよう、除去して検索する
            URLQueryItem(name: "term", value: "\(Self.stripFeaturing(name)) \(artist)"),
            URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "10"),
            URLQueryItem(name: "country", value: storefront),
        ]
        guard let url = components.url else {
            DispatchQueue.main.async { completion(.failed) }
            return
        }
        session.dataTask(with: url) { [weak self] data, _, _ in
            guard let self else { return }
            // 応答を読めなかった＝答えが得られていない。答えが得られた場合だけ
            // 「見つかった / 見つからなかった」を確定させる。
            guard let data,
                let response = try? JSONDecoder().decode(SearchResponse.self, from: data)
            else {
                DispatchQueue.main.async { completion(.failed) }
                return
            }
            let info = Self.pickBest(
                from: response.results, name: name, artist: artist, album: album
            ).map { best in
                CatalogInfo(
                    songURL: best.trackViewUrl,
                    artistURL: best.artistViewUrl,
                    albumURL: best.collectionViewUrl,
                    artworkURL: best.artworkUrl100?
                        .replacingOccurrences(of: "100x100bb", with: "512x512bb")
                )
            }
            self.queue.async { [weak self] in
                guard let self else { return }
                // 見つからなかったら次のストアで引き直す。「見つからなかった」を確定させるのは全部引いたあと
                if info == nil, storefronts.count > 1 {
                    guard query.generation == self.searchGeneration[query.source] else { return }
                    self.enqueue(query, storefronts: storefronts.dropFirst(), completion: completion)
                    return
                }
                // ネットワークエラー時はここに来ない（一時的なオフラインを恒久化しない）
                self.store(key: key, info: info)
                let outcome = info.map(CatalogOutcome.found) ?? .missing
                DispatchQueue.main.async { completion(outcome) }
            }
        }.resume()
    }

    /// 表記揺れ（アクセント・全角半角・大文字小文字）を畳んだ比較用の文字列。
    static func norm(_ s: String?) -> String {
        (s ?? "")
            .folding(
                options: [.diacriticInsensitive, .widthInsensitive, .caseInsensitive],
                locale: nil
            )
            // widthInsensitiveは全角スペース(U+3000)を折りたたまないため個別に吸収する
            .replacingOccurrences(of: "\u{3000}", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 誤マッチで無関係な曲のリンクを出さないよう、一致度の高い順にだけ採用する。
    /// feat.表記やアルバムの「- Single」サフィックスの揺れは除去した上でも比較する。
    static func pickBest(
        from results: [SearchResult],
        name: String, artist: String, album: String
    ) -> SearchResult? {
        let n = norm(name)
        let a = norm(artist)
        let al = norm(stripAlbumSuffix(album))
        let ns = norm(stripFeaturing(name))
        struct Candidate {
            let result: SearchResult
            let track: String
            let trackNoFeat: String
            let artist: String
            let album: String
        }
        // 正規化はUnicode折りたたみと正規表現を伴い軽くないため、
        // ティアごとに繰り返さず結果1件につき1回で済ませる
        let candidates = results.map { r in
            Candidate(
                result: r,
                track: norm(r.trackName),
                trackNoFeat: norm(stripFeaturing(r.trackName ?? "")),
                artist: norm(r.artistName),
                album: norm(stripAlbumSuffix(r.collectionName ?? ""))
            )
        }
        let tiers: [(Candidate) -> Bool] = [
            { $0.track == n && $0.artist == a && $0.album == al },
            { $0.track == n && $0.artist == a },
            { $0.trackNoFeat == ns && $0.artist == a },
            { $0.track == n },
            { $0.trackNoFeat == ns },
        ]
        for tier in tiers {
            if let c = candidates.first(where: tier) { return c.result }
        }
        return nil
    }

    // MARK: - 表記揺れの吸収

    private static let featParenRegex =
        #/\s*[(\[](?:featuring|feat|ft|with)[.\s][^)\]]*[)\]]/#.ignoresCase()
    private static let featTrailingRegex =
        #/\s+(?:featuring|feat|ft)\.?\s.*$/#.ignoresCase()
    private static let albumSuffixRegex =
        #/\s*-\s*(?:Single|EP)\s*$/#.ignoresCase()

    /// 「(feat. X)」「[feat. X]」や末尾の「feat. X」を除去する。
    /// 除去すると空になる場合は元の文字列を返す。
    static func stripFeaturing(_ s: String) -> String {
        let stripped =
            s
            .replacing(featParenRegex, with: "")
            .replacing(featTrailingRegex, with: "")
            .trimmingCharacters(in: .whitespaces)
        return stripped.isEmpty ? s : stripped
    }

    /// アルバム名末尾の「- Single」「- EP」を除去する。除去すると空になる場合は元の文字列を返す。
    static func stripAlbumSuffix(_ s: String) -> String {
        let stripped =
            s
            .replacing(albumSuffixRegex, with: "")
            .trimmingCharacters(in: .whitespaces)
        return stripped.isEmpty ? s : stripped
    }

    private func store(key: String, info: CatalogInfo?) {
        if cache.index(forKey: key) == nil {
            cacheOrder.append(key)
        }
        cache[key] = info
        while cacheOrder.count > cacheCapacity {
            cache.removeValue(forKey: cacheOrder.removeFirst())
        }
    }
}
