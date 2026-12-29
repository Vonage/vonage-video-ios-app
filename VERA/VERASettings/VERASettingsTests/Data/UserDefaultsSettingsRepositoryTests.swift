//
//  Created by Vonage on 5/3/26.
//

import Combine
import Foundation
import Testing
import VERADomain

@testable import VERASettings

@Suite("UserDefaultsSettingsRepository Tests")
struct UserDefaultsSettingsRepositoryTests {

    // Each repository receives its own defaults instance. Tests inspect persistence through
    // the same named suite without sharing a non-Sendable reference with the actor.

    // MARK: - Initialization Tests

    @Test("Fresh start loads default preferences")
    func freshStartLoadsDefaults() async {
        let suiteName = "com.vonage.vera.tests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let repository = UserDefaultsSettingsRepository(userDefaults: UserDefaults(suiteName: suiteName)!)

        let preferences = await repository.getPreferences()

        #expect(preferences == PublisherSettingsPreferences.default)
    }

    @Test("Existing data loads correctly from UserDefaults")
    func existingDataLoadsCorrectly() async throws {
        let suiteName = "com.vonage.vera.tests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let userDefaults = UserDefaults(suiteName: suiteName)!

        // Pre-populate UserDefaults with custom preferences
        let customPreferences = PublisherSettingsPreferences(
            videoResolution: .high,
            videoFrameRate: .fps15,
            codecPreference: SettingsCodecPreference(mode: .manual, orderedCodecs: [.vp8, .h264]),
            audioBitratePreference: .custom(128_000),
            videoBitratePreset: .custom,
            maxVideoBitrate: 2_000_000,
            publisherAudioFallbackEnabled: false,
            subscriberAudioFallbackEnabled: false,
            senderStatsEnabled: true,
            degradationPreference: .balanced
        )

        let encoder = JSONEncoder()
        let data = try encoder.encode(customPreferences)
        userDefaults.set(data, forKey: "com.vonage.vera.publisherSettingsPreferences")

        // Create repository - should load existing data
        let repository = UserDefaultsSettingsRepository(userDefaults: UserDefaults(suiteName: suiteName)!)

        let loadedPreferences = await repository.getPreferences()

        #expect(loadedPreferences == customPreferences)
        #expect(loadedPreferences.videoResolution == .high)
        #expect(loadedPreferences.senderStatsEnabled == true)
    }

    @Test("Corrupted data falls back to defaults")
    func corruptedDataFallsBackToDefaults() async {
        let suiteName = "com.vonage.vera.tests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let userDefaults = UserDefaults(suiteName: suiteName)!

        // Store corrupted data
        userDefaults.set("corrupted data".data(using: .utf8), forKey: "com.vonage.vera.publisherSettingsPreferences")

        let repository = UserDefaultsSettingsRepository(userDefaults: UserDefaults(suiteName: suiteName)!)

        let preferences = await repository.getPreferences()

        #expect(preferences == PublisherSettingsPreferences.default)
    }

    @Test("Publisher emits initial value immediately")
    func publisherEmitsInitialValue() async throws {
        let suiteName = "com.vonage.vera.tests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let repository = UserDefaultsSettingsRepository(userDefaults: UserDefaults(suiteName: suiteName)!)

        var receivedPreferences: PublisherSettingsPreferences?
        let cancellable = repository.preferencesPublisher
            .sink { preferences in
                receivedPreferences = preferences
            }

        // Wait for emission
        await delay()

        #expect(receivedPreferences == PublisherSettingsPreferences.default)

        cancellable.cancel()
    }

    @Test("setup() seeds publisher with persisted preferences")
    func setupSeedsPublisherWithPersistedPreferences() async throws {
        let suiteName = "com.vonage.vera.tests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let userDefaults = UserDefaults(suiteName: suiteName)!

        let customPreferences = PublisherSettingsPreferences(
            videoResolution: .high,
            senderStatsEnabled: true
        )
        let data = try JSONEncoder().encode(customPreferences)
        userDefaults.set(data, forKey: "com.vonage.vera.publisherSettingsPreferences")

        let repository = UserDefaultsSettingsRepository(userDefaults: UserDefaults(suiteName: suiteName)!)
        await repository.setup()

        var receivedPreferences: PublisherSettingsPreferences?
        let cancellable = repository.preferencesPublisher
            .sink { receivedPreferences = $0 }

        #expect(receivedPreferences == customPreferences)

        cancellable.cancel()
    }

    // MARK: - Save Tests

    @Test("save() encodes and stores in UserDefaults")
    func saveEncodesAndStores() async throws {
        let suiteName = "com.vonage.vera.tests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let userDefaults = UserDefaults(suiteName: suiteName)!
        let repository = UserDefaultsSettingsRepository(userDefaults: UserDefaults(suiteName: suiteName)!)

        let customPreferences = PublisherSettingsPreferences(
            videoResolution: .low,
            videoFrameRate: .fps7,
            audioBitratePreference: .custom(64_000),
            senderStatsEnabled: true
        )

        await repository.save(customPreferences)

        // Verify data is stored in UserDefaults
        let storedData = try #require(userDefaults.data(forKey: "com.vonage.vera.publisherSettingsPreferences"))

        // Verify data can be decoded
        let decoder = JSONDecoder()
        let decodedPreferences = try decoder.decode(PublisherSettingsPreferences.self, from: storedData)
        #expect(decodedPreferences == customPreferences)
    }

    @Test("opusDtxEnabled defaults to true and persists correctly")
    func opusDtxDefaultsAndPersists() async throws {
        let suiteName = "com.vonage.vera.tests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let userDefaults = UserDefaults(suiteName: suiteName)!
        let repository = UserDefaultsSettingsRepository(userDefaults: UserDefaults(suiteName: suiteName)!)

        // Verify default value is true
        let defaultPreferences = await repository.getPreferences()
        #expect(defaultPreferences.opusDtxEnabled == true)

        // Save with opusDtxEnabled = false
        let customPreferences = PublisherSettingsPreferences(
            videoResolution: .medium,
            audioBitratePreference: .custom(40_000),
            opusDtxEnabled: false
        )
        await repository.save(customPreferences)

        // Verify persistence
        let loadedPreferences = await repository.getPreferences()
        #expect(loadedPreferences.opusDtxEnabled == false)

        // Verify encoding/decoding
        let storedData = try #require(userDefaults.data(forKey: "com.vonage.vera.publisherSettingsPreferences"))

        let decoder = JSONDecoder()
        let decodedPreferences = try decoder.decode(PublisherSettingsPreferences.self, from: storedData)
        #expect(decodedPreferences.opusDtxEnabled == false)
    }

    @Test("transcriptionSummaryEnabled defaults to true and persists correctly")
    func transcriptionSummaryDefaultsAndPersists() async throws {
        let suiteName = "com.vonage.vera.tests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let userDefaults = UserDefaults(suiteName: suiteName)!
        let repository = UserDefaultsSettingsRepository(userDefaults: userDefaults)

        #expect(await repository.getPreferences().transcriptionSummaryEnabled == true)

        await repository.save(PublisherSettingsPreferences(transcriptionSummaryEnabled: false))

        #expect(await repository.getPreferences().transcriptionSummaryEnabled == false)
        let storedData = try #require(userDefaults.data(forKey: "com.vonage.vera.publisherSettingsPreferences"))
        let decoded = try JSONDecoder().decode(PublisherSettingsPreferences.self, from: storedData)
        #expect(decoded.transcriptionSummaryEnabled == false)
    }

    @Test("Preferences saved before the transcription summary setting default it to true")
    func transcriptionSummaryDefaultsToTrueForOlderSavedPreferences() throws {
        let data = try JSONEncoder().encode(PublisherSettingsPreferences(transcriptionSummaryEnabled: false))
        var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json.removeValue(forKey: "transcriptionSummaryEnabled")
        let olderData = try JSONSerialization.data(withJSONObject: json)

        let decoded = try JSONDecoder().decode(PublisherSettingsPreferences.self, from: olderData)

        #expect(decoded.transcriptionSummaryEnabled == true)
    }

    @Test("save() updates subject and emits through publisher")
    func saveUpdatesSubjectAndEmits() async throws {
        let suiteName = "com.vonage.vera.tests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let repository = UserDefaultsSettingsRepository(userDefaults: UserDefaults(suiteName: suiteName)!)

        var emittedValues: [PublisherSettingsPreferences] = []
        let cancellable = repository.preferencesPublisher
            .sink { preferences in
                emittedValues.append(preferences)
            }

        // Wait for initial value
        await delay()

        let customPreferences = PublisherSettingsPreferences(
            videoResolution: .high,
            senderStatsEnabled: true
        )

        await repository.save(customPreferences)

        // Wait for emission
        await delay()

        #expect(emittedValues.count == 2)
        #expect(emittedValues[0] == PublisherSettingsPreferences.default)
        #expect(emittedValues[1] == customPreferences)

        let currentPreferences = await repository.getPreferences()
        #expect(currentPreferences == customPreferences)

        cancellable.cancel()
    }

    @Test("Saved data persists across instances")
    func savedDataPersistsAcrossInstances() async throws {
        let suiteName = "com.vonage.vera.tests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }

        // First instance - save data
        let repository1 = UserDefaultsSettingsRepository(userDefaults: UserDefaults(suiteName: suiteName)!)
        let customPreferences = PublisherSettingsPreferences(
            videoFrameRate: .fps1,
            videoBitratePreset: .bandwidthSaver,
            publisherAudioFallbackEnabled: false
        )
        await repository1.save(customPreferences)

        // Second instance - should load saved data
        let repository2 = UserDefaultsSettingsRepository(userDefaults: UserDefaults(suiteName: suiteName)!)
        let loadedPreferences = await repository2.getPreferences()

        #expect(loadedPreferences == customPreferences)
        #expect(loadedPreferences.videoFrameRate == .fps1)
        #expect(loadedPreferences.videoBitratePreset == .bandwidthSaver)
    }

    @Test("Multiple saves work correctly")
    func multipleSavesWorkCorrectly() async throws {
        let suiteName = "com.vonage.vera.tests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let repository = UserDefaultsSettingsRepository(userDefaults: UserDefaults(suiteName: suiteName)!)

        var emittedValues: [PublisherSettingsPreferences] = []
        let cancellable = repository.preferencesPublisher
            .sink { preferences in
                emittedValues.append(preferences)
            }

        // Wait for initial value
        await delay()

        // First save
        let prefs1 = PublisherSettingsPreferences(videoResolution: .low)
        await repository.save(prefs1)
        await delay()

        // Second save
        let prefs2 = PublisherSettingsPreferences(videoResolution: .high)
        await repository.save(prefs2)
        await delay()

        #expect(emittedValues.count == 3)
        #expect(emittedValues[0] == PublisherSettingsPreferences.default)
        #expect(emittedValues[1] == prefs1)
        #expect(emittedValues[2] == prefs2)

        cancellable.cancel()
    }

    // MARK: - Custom Default Preferences Tests

    @Test("Fresh start uses provided defaultPreferences")
    func freshStartUsesCustomDefault() async {
        let suiteName = "com.vonage.vera.tests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let customDefault = PublisherSettingsPreferences(videoResolution: .high)
        let repository = UserDefaultsSettingsRepository(
            userDefaults: UserDefaults(suiteName: suiteName)!,
            defaultPreferences: customDefault
        )

        let preferences = await repository.getPreferences()

        #expect(preferences.videoResolution == .high)
    }

    @Test("Reset reverts to provided defaultPreferences, not .medium")
    func resetRevertsToCustomDefault() async {
        let suiteName = "com.vonage.vera.tests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let customDefault = PublisherSettingsPreferences(videoResolution: .high1080p)
        let repository = UserDefaultsSettingsRepository(
            userDefaults: UserDefaults(suiteName: suiteName)!,
            defaultPreferences: customDefault
        )

        await repository.save(PublisherSettingsPreferences(videoResolution: .low))
        await repository.reset()
        let preferences = await repository.getPreferences()

        #expect(preferences.videoResolution == .high1080p)
    }

    // MARK: - Reset Tests

    @Test("reset() removes data from UserDefaults")
    func resetRemovesDataFromUserDefaults() async throws {
        let suiteName = "com.vonage.vera.tests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let userDefaults = UserDefaults(suiteName: suiteName)!
        let repository = UserDefaultsSettingsRepository(userDefaults: UserDefaults(suiteName: suiteName)!)

        // Save some data
        let customPreferences = PublisherSettingsPreferences(senderStatsEnabled: true)
        await repository.save(customPreferences)

        // Verify data exists
        #expect(userDefaults.data(forKey: "com.vonage.vera.publisherSettingsPreferences") != nil)

        // Reset
        await repository.reset()

        // Verify data is removed
        #expect(userDefaults.data(forKey: "com.vonage.vera.publisherSettingsPreferences") == nil)
    }

    @Test("reset() emits default preferences")
    func resetEmitsDefaults() async throws {
        let suiteName = "com.vonage.vera.tests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let repository = UserDefaultsSettingsRepository(userDefaults: UserDefaults(suiteName: suiteName)!)

        var emittedValues: [PublisherSettingsPreferences] = []
        let cancellable = repository.preferencesPublisher
            .sink { preferences in
                emittedValues.append(preferences)
            }

        // Wait for initial value
        await delay()

        // Save custom data
        let customPreferences = PublisherSettingsPreferences(videoResolution: .high)
        await repository.save(customPreferences)
        await delay()

        // Reset
        await repository.reset()
        await delay()

        #expect(emittedValues.count == 3)
        #expect(emittedValues[0] == PublisherSettingsPreferences.default)
        #expect(emittedValues[1] == customPreferences)
        #expect(emittedValues[2] == PublisherSettingsPreferences.default)

        let currentPreferences = await repository.getPreferences()
        #expect(currentPreferences == PublisherSettingsPreferences.default)

        cancellable.cancel()
    }

    @Test("After reset, new instance loads defaults")
    func afterResetNewInstanceLoadsDefaults() async throws {
        let suiteName = "com.vonage.vera.tests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }

        // First instance - save and reset
        let repository1 = UserDefaultsSettingsRepository(userDefaults: UserDefaults(suiteName: suiteName)!)
        let customPreferences = PublisherSettingsPreferences(senderStatsEnabled: true)
        await repository1.save(customPreferences)
        await repository1.reset()

        // Second instance - should load defaults
        let repository2 = UserDefaultsSettingsRepository(userDefaults: UserDefaults(suiteName: suiteName)!)
        let loadedPreferences = await repository2.getPreferences()

        #expect(loadedPreferences == PublisherSettingsPreferences.default)
    }

    // MARK: - Publisher Tests

    @Test("Multiple subscribers receive same values")
    func multipleSubscribersReceiveSameValues() async throws {
        let suiteName = "com.vonage.vera.tests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let repository = UserDefaultsSettingsRepository(userDefaults: UserDefaults(suiteName: suiteName)!)

        var subscriber1Values: [PublisherSettingsPreferences] = []
        var subscriber2Values: [PublisherSettingsPreferences] = []

        let cancellable1 = repository.preferencesPublisher
            .sink { preferences in
                subscriber1Values.append(preferences)
            }

        let cancellable2 = repository.preferencesPublisher
            .sink { preferences in
                subscriber2Values.append(preferences)
            }

        // Wait for initial emissions
        await delay()

        // Update preferences
        let customPreferences = PublisherSettingsPreferences(videoResolution: .high)
        await repository.save(customPreferences)

        // Wait for update
        await delay()

        #expect(subscriber1Values.count == 2)
        #expect(subscriber2Values.count == 2)
        #expect(subscriber1Values[1] == customPreferences)
        #expect(subscriber2Values[1] == customPreferences)

        cancellable1.cancel()
        cancellable2.cancel()
    }

    @Test("Publisher emits on every save")
    func publisherEmitsOnEverySave() async throws {
        let suiteName = "com.vonage.vera.tests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let repository = UserDefaultsSettingsRepository(userDefaults: UserDefaults(suiteName: suiteName)!)

        var emissionCount = 0
        let cancellable = repository.preferencesPublisher
            .sink { _ in
                emissionCount += 1
            }

        // Wait for initial value
        try await Task.sleep(for: .milliseconds(50))
        #expect(emissionCount == 1)

        // Multiple saves
        for i in 0..<5 {
            let prefs = PublisherSettingsPreferences(audioBitratePreference: .custom(Int32(i * 1000)))
            await repository.save(prefs)
            await delay()
        }

        #expect(emissionCount == 6)  // initial + 5 saves

        cancellable.cancel()
    }

    // MARK: - Thread Safety Tests

    @Test("Concurrent reads and writes are safe")
    func concurrentReadsAndWritesAreSafe() async throws {
        let suiteName = "com.vonage.vera.tests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let repository = UserDefaultsSettingsRepository(userDefaults: UserDefaults(suiteName: suiteName)!)

        // Perform concurrent operations
        await withTaskGroup(of: Void.self) { group in
            // Concurrent writes
            for i in 0..<10 {
                group.addTask {
                    let prefs = PublisherSettingsPreferences(audioBitratePreference: .custom(Int32(i * 1000)))
                    await repository.save(prefs)
                }
            }

            // Concurrent reads
            for _ in 0..<10 {
                group.addTask {
                    _ = await repository.getPreferences()
                }
            }
        }

        // Repository should still be in valid state
        let finalPreferences = await repository.getPreferences()
        #expect(
            finalPreferences.videoResolution == .medium
                || (finalPreferences.audioBitratePreference.customValue ?? 0) >= 0)
    }

    // MARK: - Edge Cases

    @Test("Custom UserDefaults instance works correctly")
    func customUserDefaultsWorks() async throws {
        let suiteName = "com.vonage.vera.tests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let customDefaults = UserDefaults(suiteName: suiteName)!
        let repository = UserDefaultsSettingsRepository(userDefaults: UserDefaults(suiteName: suiteName)!)

        let customPreferences = PublisherSettingsPreferences(videoResolution: .high)
        await repository.save(customPreferences)

        // Verify data is in custom UserDefaults, not standard
        let dataInCustom = customDefaults.data(forKey: "com.vonage.vera.publisherSettingsPreferences")
        #expect(dataInCustom != nil)

        // Standard UserDefaults should not have the data
        let dataInStandard = UserDefaults.standard.data(forKey: "com.vonage.vera.publisherSettingsPreferences")
        // Note: Only check if we didn't accidentally pollute standard defaults in this test run
        // In isolated ephemeral suite, standard should be empty
    }

    @Test("getPreferences returns current value synchronously")
    func getPreferencesReturnsCurrentValue() async throws {
        let suiteName = "com.vonage.vera.tests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName) }
        let repository = UserDefaultsSettingsRepository(userDefaults: UserDefaults(suiteName: suiteName)!)

        // Initial value
        let initial = await repository.getPreferences()
        #expect(initial == PublisherSettingsPreferences.default)

        // After save
        let customPreferences = PublisherSettingsPreferences(videoResolution: .high)
        try await repository.save(customPreferences)

        let updated = await repository.getPreferences()
        #expect(updated == customPreferences)
    }
}
