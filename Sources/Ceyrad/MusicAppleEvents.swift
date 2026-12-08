import Foundation
import os

/// Music への問い合わせは「通知発火時 or Music起動直後の初期化時」のみ。定期ポーリングはしない。
///
/// NSAppleScript を使わず、Apple Event を直接送る。NSAppleScript は初回の実行で AppleScript の実行環境を
/// プロセスに読み込み（実測で常駐メモリ +11MB）、以後ディスクの状態が変わるたびに解放されない
/// 内部データ（CarbonCore の FileIDMap、1個約10KB）を溜めていく。Apple Event だけならどちらも起きない。
///
/// 実行は専用シリアルキューで行い、メインスレッドをブロックしない
/// （Music無応答時やオートメーション許可ダイアログ待ちでUIが固まらないように）。
enum MusicAppleEvents {
    /// 直近の呼び出しがオートメーション権限拒否(-1743)で失敗したか。
    /// メニューバーの警告表示に使う。メインスレッドからのみ触る。
    private(set) static var notAuthorized = false

    private static let log = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "Ceyrad", category: "AppleEvents"
    )
    private static let queue = DispatchQueue(label: "music-apple-events", qos: .userInitiated)
    private static let target = NSAppleEventDescriptor(bundleIdentifier: AppleMusic.bundleId)
    /// AppleScript の既定と同じ。許可ダイアログに答えるまでの待ちもここに含まれる。
    private static let timeout: TimeInterval = 120

    /// Music の辞書（`sdef /System/Applications/Music.app`）と Apple Event の共通コード。
    private enum Code {
        static let playerState = fourCharCode("pPlS")
        static let playerPosition = fourCharCode("pPos")
        static let currentTrack = fourCharCode("pTrk")
        static let allProperties = fourCharCode("pALL")
        static let name = fourCharCode("pnam")
        static let artist = fourCharCode("pArt")
        static let album = fourCharCode("pAlb")
        static let duration = fourCharCode("pDur")
        static let playing = fourCharCode("kPSP")
        static let paused = fourCharCode("kPSp")
    }

    /// -1743 = errAEEventNotPermitted（オートメーション権限なし）
    private static let notPermitted = -1743
    /// -1728 = errAENoSuchObject。停止中に `current track` を訊くと返る。
    private static let noSuchObject = -1728

    /// 現在の再生位置（秒）。通知に含まれないためここでのみ補完する。completionはメインスレッド。
    static func playerPosition(completion: @escaping (Double?) -> Void) {
        queue.async {
            let position = fetch(property(Code.playerPosition)).flatMap(number(from:))
            DispatchQueue.main.async { completion(position) }
        }
    }

    /// 本アプリ起動時にMusicが既に再生中だった場合の初期状態取得。
    /// 通知は状態変化時にしか飛ばないため、この1回だけ能動的に取得する。completionはメインスレッド。
    /// 状態そのものを訊けなかったときは `nil`（呼び出し側が再試行する）。
    static func currentState(completion: @escaping ((PlayerState, TrackInfo?)?) -> Void) {
        queue.async {
            let result = fetch(property(Code.playerState)).map { stateDescriptor in
                let state = playerState(from: stateDescriptor)
                guard state != .stopped,
                    let properties = fetch(
                        property(Code.allProperties, of: property(Code.currentTrack)),
                        expecting: noSuchObject)
                else { return (state, nil as TrackInfo?) }
                // 取れなかった位置は先頭扱い。表示を出さないより、0から進めるほうがまし。
                let position = fetch(property(Code.playerPosition)).flatMap(number(from:)) ?? 0
                return (state, track(from: properties, position: position))
            }
            DispatchQueue.main.async { completion(result) }
        }
    }

    // MARK: - Decoding

    static func playerState(from descriptor: NSAppleEventDescriptor) -> PlayerState {
        switch descriptor.enumCodeValue {
        case Code.playing: return .playing
        case Code.paused: return .paused
        default: return .stopped
        }
    }

    /// 整数・実数のどちらで返っても秒として読む。`missing value`（停止中の位置など）は `nil`。
    static func number(from descriptor: NSAppleEventDescriptor) -> Double? {
        descriptor.coerce(toDescriptorType: fourCharCode("doub"))?.doubleValue
    }

    /// `properties of current track` のレコードから。
    static func track(from properties: NSAppleEventDescriptor, position: Double?) -> TrackInfo {
        TrackInfo(
            name: properties.forKeyword(Code.name)?.stringValue ?? "",
            artist: properties.forKeyword(Code.artist)?.stringValue ?? "",
            album: properties.forKeyword(Code.album)?.stringValue ?? "",
            durationSec: properties.forKeyword(Code.duration).flatMap(number(from:)),
            positionSec: position
        )
    }

    // MARK: - Sending

    /// `get <specifier>` を送って結果を返す。失敗はログに残して `nil`。
    /// `expecting` に渡したエラー番号は、起こりうる答えとしてログに残さない。
    private static func fetch(
        _ specifier: NSAppleEventDescriptor, expecting expected: Int? = nil
    ) -> NSAppleEventDescriptor? {
        let event = NSAppleEventDescriptor(
            eventClass: fourCharCode("core"), eventID: fourCharCode("getd"),
            targetDescriptor: target,
            returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID)
        )
        event.setParam(specifier, forKeyword: keyDirectObject)
        var value: NSAppleEventDescriptor?
        var errorCode: Int?
        do {
            let reply = try event.sendEvent(options: [.waitForReply], timeout: timeout)
            // 相手側のエラーは例外にならず、返信の `errn` に入る。
            if let number = reply.paramDescriptor(forKeyword: fourCharCode("errn")) {
                errorCode = Int(number.int32Value)
            } else {
                value = reply.paramDescriptor(forKeyword: keyDirectObject)
            }
        } catch {
            errorCode = (error as NSError).code
        }

        if let errorCode, errorCode != expected {
            log.error("Apple Event to Music failed: \(errorCode, privacy: .public)")
        }
        let denied = errorCode == notPermitted
        DispatchQueue.main.async { notAuthorized = denied }
        return value
    }

    /// `<code> of <container>`。container を省くとアプリケーション自身のプロパティ。
    private static func property(
        _ code: FourCharCode, of container: NSAppleEventDescriptor = .null()
    ) -> NSAppleEventDescriptor {
        let specifier = NSAppleEventDescriptor.record().coerce(toDescriptorType: fourCharCode("obj "))!
        specifier.setDescriptor(NSAppleEventDescriptor(typeCode: fourCharCode("prop")), forKeyword: fourCharCode("want"))
        specifier.setDescriptor(NSAppleEventDescriptor(enumCode: fourCharCode("prop")), forKeyword: fourCharCode("form"))
        specifier.setDescriptor(NSAppleEventDescriptor(typeCode: code), forKeyword: fourCharCode("seld"))
        specifier.setDescriptor(container, forKeyword: fourCharCode("from"))
        return specifier
    }

    private static let keyDirectObject = fourCharCode("----")
}

/// `"pPos"` → `0x70506F73`。SDK の定数は Swift から Int で見えて型が合わないので、文字から作る。
func fourCharCode(_ code: StaticString) -> FourCharCode {
    precondition(code.utf8CodeUnitCount == 4, "four-char code must be 4 ASCII bytes: \(code)")
    return code.withUTF8Buffer { $0.reduce(0) { $0 << 8 | FourCharCode($1) } }
}
