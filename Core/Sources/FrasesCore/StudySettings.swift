import Foundation

public struct StudySettings: Codable, Hashable, Sendable {
    public var newPerDay = 20
    /// The chance of remembering a card that you're aiming for when it comes back.
    public var retention = 0.9
    /// Sentences made only of words more common than this rank are never introduced. 0 starts at the beginning.
    public var startingDifficulty = 0
    /// Play the recording as soon as the answer shows.
    public var playsAutomatically = true
    /// New cards asked for on top of the daily number, on one day only.
    var extraNew = 0
    var extraNewDay = 0

    public init() {}

    /// Anything missing keeps its default, so settings saved by an older version still load.
    public init(from decoder: any Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        newPerDay = try saved.decodeIfPresent(Int.self, forKey: .newPerDay) ?? newPerDay
        retention = try saved.decodeIfPresent(Double.self, forKey: .retention) ?? retention
        startingDifficulty = try saved.decodeIfPresent(Int.self, forKey: .startingDifficulty) ?? startingDifficulty
        playsAutomatically = try saved.decodeIfPresent(Bool.self, forKey: .playsAutomatically) ?? playsAutomatically
        extraNew = try saved.decodeIfPresent(Int.self, forKey: .extraNew) ?? extraNew
        extraNewDay = try saved.decodeIfPresent(Int.self, forKey: .extraNewDay) ?? extraNewDay
    }
}
