//
//  Created by Vonage on 27/02/2026.
//

import Combine
import Foundation
import VERADomain

/// Persists ``PublisherSettingsPreferences`` in `UserDefaults`.
///
/// Each property of ``PublisherSettingsPreferences`` is encoded as a single
/// JSON blob under the key ``UserDefaultsSettingsRepository/storeKey``.
public actor UserDefaultsSettingsRepository: PublisherSettingsRepository {

    // MARK: - Constants

    /// The UserDefaults key used to store publisher settings preferences.
    static let storeKey = "com.vonage.vera.publisherSettingsPreferences"

    // MARK: - Properties

    /// The UserDefaults instance used for persistence.
    private let userDefaults: UserDefaults

    /// The preferences to use when no data is persisted, either on first launch or after `reset()`.
    private let defaultPreferences: PublisherSettingsPreferences

    /// Subject that holds the current settings and notifies observers of changes.
    private nonisolated let subject: CurrentValueRelay<PublisherSettingsPreferences, Never>

    /// A publisher that emits the current preferences whenever they change.
    public nonisolated var preferencesPublisher: AnyPublisher<PublisherSettingsPreferences, Never> {
        subject.publisher
    }

    // MARK: - Init

    /// Creates a new UserDefaults-backed settings repository.
    ///
    /// - Parameters:
    ///   - userDefaults: The UserDefaults instance to use. Defaults to `.standard`.
    ///   - defaultPreferences: The preferences to use when no data is persisted.
    ///     Defaults to `PublisherSettingsPreferences.default`.
    public init(
        userDefaults: UserDefaults = .standard,
        defaultPreferences: PublisherSettingsPreferences = .default
    ) {
        self.userDefaults = userDefaults
        self.defaultPreferences = defaultPreferences
        self.subject = CurrentValueRelay(defaultPreferences)
    }

    public func setup() async {
        guard let persisted = load(from: userDefaults) else { return }
        subject.send(persisted)
    }

    // MARK: - PublisherSettingsRepository

    /// Retrieves the current preferences from UserDefaults or returns the default values.
    ///
    /// If no persisted data is found, returns the default preferences.
    ///
    /// - Returns: The current publisher settings preferences.
    public func getPreferences() async -> PublisherSettingsPreferences {
        let initial = load(from: userDefaults) ?? subject.value
        if initial != subject.value {
            subject.send(initial)
        }
        return subject.value
    }

    /// Saves the given preferences to UserDefaults and notifies observers.
    ///
    /// - Parameter preferences: The preferences to persist.
    public func save(_ preferences: PublisherSettingsPreferences) async {
        if let data = try? JSONEncoder().encode(preferences) {
            userDefaults.set(data, forKey: Self.storeKey)
        }
        subject.send(preferences)
    }

    /// Resets all preferences to their default values.
    ///
    /// Removes the persisted data from UserDefaults and emits the default preferences.
    public func reset() async {
        userDefaults.removeObject(forKey: Self.storeKey)
        subject.send(defaultPreferences)
    }

    /// Loads preferences from UserDefaults.
    ///
    /// - Parameter userDefaults: The UserDefaults instance to read from.
    /// - Returns: The decoded preferences, or `nil` if no data exists or decoding fails.
    private func load(from userDefaults: UserDefaults) -> PublisherSettingsPreferences? {
        guard let data = userDefaults.data(forKey: Self.storeKey) else { return nil }
        return try? JSONDecoder().decode(PublisherSettingsPreferences.self, from: data)
    }
}
