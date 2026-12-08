import Foundation
import XCTest

@testable import Ceyrad

/// Music が返す Apple Event の値（型は `sdef /System/Applications/Music.app` と実機の返信で確認）の読み方。
final class MusicAppleEventsTests: XCTestCase {
    func testPlayerStateEnumerations() {
        XCTAssertEqual(MusicAppleEvents.playerState(from: enumeration("kPSP")), .playing)
        XCTAssertEqual(MusicAppleEvents.playerState(from: enumeration("kPSp")), .paused)
        XCTAssertEqual(MusicAppleEvents.playerState(from: enumeration("kPSS")), .stopped)
        // 早送り・巻き戻しは表示しない
        XCTAssertEqual(MusicAppleEvents.playerState(from: enumeration("kPSF")), .stopped)
    }

    func testNumbersInEitherWidthAreSeconds() {
        // 曲の長さは単精度実数、音量などは整数で返る
        var single: Float32 = 184.5
        let duration = NSAppleEventDescriptor(descriptorType: fourCharCode("sing"), bytes: &single, length: 4)!
        XCTAssertEqual(MusicAppleEvents.number(from: duration), 184.5)
        XCTAssertEqual(MusicAppleEvents.number(from: NSAppleEventDescriptor(int32: 270)), 270)
        XCTAssertEqual(MusicAppleEvents.number(from: NSAppleEventDescriptor(double: 12.25)), 12.25)
    }

    func testMissingValueIsNoNumber() {
        // 停止中の再生位置や、クラウドにしかない曲の長さ
        let missing = NSAppleEventDescriptor(typeCode: fourCharCode("msng"))
        XCTAssertNil(MusicAppleEvents.number(from: missing))
    }

    func testTrackFromPropertiesRecord() {
        let properties = NSAppleEventDescriptor.record()
        properties.setDescriptor(NSAppleEventDescriptor(string: "Song"), forKeyword: fourCharCode("pnam"))
        properties.setDescriptor(NSAppleEventDescriptor(string: "Artist"), forKeyword: fourCharCode("pArt"))
        properties.setDescriptor(NSAppleEventDescriptor(string: "Album"), forKeyword: fourCharCode("pAlb"))
        properties.setDescriptor(NSAppleEventDescriptor(double: 200.5), forKeyword: fourCharCode("pDur"))

        let track = MusicAppleEvents.track(from: properties, position: 12.25)
        XCTAssertEqual(track.name, "Song")
        XCTAssertEqual(track.artist, "Artist")
        XCTAssertEqual(track.album, "Album")
        XCTAssertEqual(track.durationSec, 200.5)
        XCTAssertEqual(track.positionSec, 12.25)
    }

    func testTrackWithMissingFieldsKeepsWhatIsThere() {
        let properties = NSAppleEventDescriptor.record()
        properties.setDescriptor(NSAppleEventDescriptor(string: "Song"), forKeyword: fourCharCode("pnam"))
        properties.setDescriptor(NSAppleEventDescriptor(typeCode: fourCharCode("msng")), forKeyword: fourCharCode("pDur"))

        let track = MusicAppleEvents.track(from: properties, position: nil)
        XCTAssertEqual(track.name, "Song")
        XCTAssertEqual(track.artist, "")
        XCTAssertEqual(track.album, "")
        XCTAssertNil(track.durationSec)
        XCTAssertNil(track.positionSec)
    }

    private func enumeration(_ code: StaticString) -> NSAppleEventDescriptor {
        NSAppleEventDescriptor(enumCode: fourCharCode(code))
    }
}
