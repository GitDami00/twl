import Foundation

public enum AppMode: String, Codable, CaseIterable, Equatable {
    case breakReminder = "reminder"
    case pomodoro = "pomodoro"

    public var displayName: String {
        switch self {
        case .breakReminder: return "Promemoria"
        case .pomodoro: return "Pomodoro"
        }
    }
}

public enum SessionType: String, Codable, CaseIterable, Equatable {
    case focus = "focus"
    case shortBreak = "shortBreak"
    case longBreak = "longBreak"

    public var displayName: String {
        switch self {
        case .focus: return "Focus"
        case .shortBreak: return "Pausa Breve"
        case .longBreak: return "Pausa Lunga"
        }
    }
}

public struct SessionRecord: Identifiable, Codable, Equatable {
    public let id: UUID
    public let startedAt: Date
    public let endedAt: Date
    public let type: SessionType
    public let plannedDuration: TimeInterval
    public let actualDuration: TimeInterval
    public let completed: Bool
    public let pomodoroIndex: Int
    public let mode: AppMode

    public init(
        id: UUID = UUID(),
        startedAt: Date,
        endedAt: Date,
        type: SessionType,
        plannedDuration: TimeInterval,
        actualDuration: TimeInterval,
        completed: Bool,
        pomodoroIndex: Int,
        mode: AppMode = .pomodoro
    ) {
        self.id = id
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.type = type
        self.plannedDuration = plannedDuration
        self.actualDuration = actualDuration
        self.completed = completed
        self.pomodoroIndex = pomodoroIndex
        self.mode = mode
    }

    private enum CodingKeys: String, CodingKey {
        case id, startedAt, endedAt, type, plannedDuration, actualDuration, completed, pomodoroIndex, mode
    }

    /// Records written before `mode` existed (BreakReminder, up to 4 Nov 2026) have no such key:
    /// they were all Pomodoro sessions, so they decode as `.pomodoro` instead of failing.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        startedAt = try c.decode(Date.self, forKey: .startedAt)
        endedAt = try c.decode(Date.self, forKey: .endedAt)
        type = try c.decode(SessionType.self, forKey: .type)
        plannedDuration = try c.decode(TimeInterval.self, forKey: .plannedDuration)
        actualDuration = try c.decode(TimeInterval.self, forKey: .actualDuration)
        completed = try c.decode(Bool.self, forKey: .completed)
        pomodoroIndex = try c.decode(Int.self, forKey: .pomodoroIndex)
        mode = try c.decodeIfPresent(AppMode.self, forKey: .mode) ?? .pomodoro
    }
}
