import AppKit
import CoreGraphics
import Foundation
import IOKit.hid
import SwiftUI
import Testing
@testable import macos_support_tools

struct macos_support_toolsTests {
    @Test func appVersionInfoReadsBundleMetadata() {
        #expect(!AppVersionInfo.version.isEmpty)
    }


    @Test func hidDeviceClassifierRejectsKeyboardDevices() {
        let keyboardUsage = HIDDeviceDescriptor(
            productName: "Magic Keyboard",
            primaryUsagePage: kHIDPage_GenericDesktop,
            primaryUsage: kHIDUsage_GD_Keyboard,
            isBuiltIn: false
        )
        let keyboardNamedMouseCollection = HIDDeviceDescriptor(
            productName: "USB Keyboard",
            primaryUsagePage: kHIDPage_GenericDesktop,
            primaryUsage: kHIDUsage_GD_Mouse,
            isBuiltIn: false
        )

        #expect(!HIDDeviceClassifier.isExternalMouseCandidate(keyboardUsage))
        #expect(!HIDDeviceClassifier.isExternalMouseCandidate(keyboardNamedMouseCollection))
    }

    @Test func hidDeviceClassifierAcceptsExternalMouseDevices() {
        let mouse = HIDDeviceDescriptor(
            productName: "MX Master 3S",
            primaryUsagePage: kHIDPage_GenericDesktop,
            primaryUsage: kHIDUsage_GD_Mouse,
            isBuiltIn: false
        )
        let pointer = HIDDeviceDescriptor(
            productName: "External Pointing Device",
            primaryUsagePage: kHIDPage_GenericDesktop,
            primaryUsage: kHIDUsage_GD_Pointer,
            isBuiltIn: false
        )

        #expect(HIDDeviceClassifier.isExternalMouseCandidate(mouse))
        #expect(HIDDeviceClassifier.isExternalMouseCandidate(pointer))
    }

    @Test func hidDeviceClassifierRejectsBuiltInDevices() {
        let builtInMouse = HIDDeviceDescriptor(
            productName: "Apple Internal Mouse",
            primaryUsagePage: kHIDPage_GenericDesktop,
            primaryUsage: kHIDUsage_GD_Mouse,
            isBuiltIn: true
        )

        #expect(!HIDDeviceClassifier.isExternalMouseCandidate(builtInMouse))
    }

    @Test func cleanupScanIncludesPackageDescendantSizes() throws {
        let fileManager = FileManager.default
        let rootURL = fileManager.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let appBundleURL = rootURL.appending(path: "LargeFixture.app", directoryHint: .isDirectory)
        let payloadDirectoryURL = appBundleURL.appending(path: "Contents/MacOS", directoryHint: .isDirectory)
        let payloadURL = payloadDirectoryURL.appending(path: "payload.bin")
        let payload = Data(repeating: 0xAB, count: 16 * 1024)

        try fileManager.createDirectory(at: payloadDirectoryURL, withIntermediateDirectories: true)
        try payload.write(to: payloadURL)
        defer {
            try? fileManager.removeItem(at: rootURL)
        }

        let category = CleanupCategory(
            id: .trash,
            title: "Test Trash",
            subtitle: "Fixture category",
            systemImage: "trash",
            paths: [rootURL],
            riskLevel: .review
        )

        let result = try CleanupManager.scan(category: category)

        #expect(result.itemCount == 1)
        #expect(result.items.first?.url.resolvingSymlinksInPath() == appBundleURL.resolvingSymlinksInPath())
        #expect(result.items.first?.isDirectory == true)
        #expect(result.totalBytes >= Int64(payload.count))
    }

    @Test func cleanupScanCountsNestedDirectorySizes() throws {
        let fileManager = FileManager.default
        let rootURL = fileManager.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let trashItemURL = rootURL.appending(path: "trash-item", directoryHint: .isDirectory)
        let nestedDirURL = trashItemURL.appending(path: "nested", directoryHint: .isDirectory)
        let fileInNestedURL = nestedDirURL.appending(path: "file.bin")
        let fileData = Data(repeating: 0xCD, count: 8192)

        try fileManager.createDirectory(at: nestedDirURL, withIntermediateDirectories: true)
        try fileData.write(to: fileInNestedURL)
        defer {
            try? fileManager.removeItem(at: rootURL)
        }

        let category = CleanupCategory(
            id: .trash,
            title: "Test Trash",
            subtitle: "Fixture category",
            systemImage: "trash",
            paths: [rootURL],
            riskLevel: .review
        )

        let result = try CleanupManager.scan(category: category)

        #expect(result.itemCount == 1)
        #expect(result.items.first?.isDirectory == true)
        // Verify that nested directory size is included in total
        #expect(result.totalBytes >= Int64(fileData.count))
    }

    @Test func cleanupScanIgnoresZeroByteCandidates() throws {
        let fileManager = FileManager.default
        let rootURL = fileManager.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let emptyFileURL = rootURL.appending(path: "empty.tmp")
        let payloadURL = rootURL.appending(path: "payload.tmp")

        try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
        try Data().write(to: emptyFileURL)
        try Data("payload".utf8).write(to: payloadURL)
        defer {
            try? fileManager.removeItem(at: rootURL)
        }

        let category = CleanupCategory(
            id: .trash,
            title: "Test Trash",
            subtitle: "Fixture category",
            systemImage: "trash",
            paths: [rootURL],
            riskLevel: .review
        )

        let result = try CleanupManager.scan(category: category)

        #expect(result.itemCount == 1)
        #expect(result.items.map { $0.url.resolvingSymlinksInPath() } == [payloadURL.resolvingSymlinksInPath()])
        #expect(result.items.first?.isDirectory == false)
        #expect(result.totalBytes > 0)
    }

    @Test func cleanupScanTracksFilePathsAsNonDirectories() throws {
        let fileManager = FileManager.default
        let rootURL = fileManager.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let payloadURL = rootURL.appending(path: "payload.tmp")

        try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
        try Data("payload".utf8).write(to: payloadURL)
        defer {
            try? fileManager.removeItem(at: rootURL)
        }

        let category = CleanupCategory(
            id: .trash,
            title: "Test Trash",
            subtitle: "Fixture category",
            systemImage: "trash",
            paths: [payloadURL],
            riskLevel: .review
        )

        let result = try CleanupManager.scan(category: category)

        #expect(result.itemCount == 1)
        #expect(result.items.first?.url.resolvingSymlinksInPath() == payloadURL.resolvingSymlinksInPath())
        #expect(result.items.first?.modifiedDate != nil)
        #expect(result.items.first?.isDirectory == false)
        #expect(result.totalBytes > 0)
    }

    @Test @MainActor func cleanupCandidateRowsUseStoredDirectoryMetadata() {
        let folderItem = CleanupItem(
            url: URL(filePath: "/tmp/CleanupFixture"),
            size: 1,
            modifiedDate: nil,
            isDirectory: true
        )
        let fileItem = CleanupItem(
            url: URL(filePath: "/tmp/CleanupFixture.log"),
            size: 1,
            modifiedDate: nil,
            isDirectory: false
        )

        _ = CleanupCandidateRow(item: folderItem).body
        _ = CleanupCandidateRow(item: fileItem).body
    }

    @Test func cleanupMovesDeletableItemsToTrash() throws {
        let firstURL = URL(filePath: "/tmp/cleanup-first")
        let secondURL = URL(filePath: "/tmp/cleanup-second")
        let firstItem = CleanupItem(url: firstURL, size: 1024, modifiedDate: nil)
        let secondItem = CleanupItem(url: secondURL, size: 2048, modifiedDate: nil)
        let recorder = TrashRecorder()

        let result = CleanupManager.clean(
            items: [firstItem, secondItem],
            fileClient: CleanupFileClient(
                fileExists: { _ in true },
                isDeletable: { _ in true },
                trashItem: { recorder.record($0) }
            )
        )

        #expect(result.trashedItems.map(\.url) == [firstURL, secondURL])
        #expect(result.trashedBytes == 3072)
        #expect(result.skippedItems.isEmpty)
        #expect(recorder.urls == [firstURL, secondURL])
    }

    @Test func cleanupSkipsMissingAndPermissionDeniedItems() throws {
        let missingURL = URL(filePath: "/tmp/missing")
        let deniedURL = URL(filePath: "/tmp/denied")
        let allowedURL = URL(filePath: "/tmp/allowed")
        let missingItem = CleanupItem(url: missingURL, size: 1, modifiedDate: nil)
        let deniedItem = CleanupItem(url: deniedURL, size: 2, modifiedDate: nil)
        let allowedItem = CleanupItem(url: allowedURL, size: 4, modifiedDate: nil)
        let recorder = TrashRecorder()

        let result = CleanupManager.clean(
            items: [missingItem, deniedItem, allowedItem],
            fileClient: CleanupFileClient(
                fileExists: { $0 != missingURL },
                isDeletable: { $0 != deniedURL },
                trashItem: { recorder.record($0) }
            )
        )

        #expect(result.trashedItems.map(\.url) == [allowedURL])
        #expect(result.skippedItems.map { $0.item.url } == [missingURL, deniedURL])
        #expect(result.skippedItems.map(\.reason) == ["Item no longer exists.", "Permission denied."])
        #expect(result.skippedBytes == 3)
        #expect(recorder.urls == [allowedURL])
    }

    @Test func cleanupReportsTrashErrorsAndContinues() throws {
        let failingURL = URL(filePath: "/tmp/failing")
        let succeedingURL = URL(filePath: "/tmp/succeeding")
        let failingItem = CleanupItem(url: failingURL, size: 8, modifiedDate: nil)
        let succeedingItem = CleanupItem(url: succeedingURL, size: 16, modifiedDate: nil)
        let recorder = TrashRecorder(failingURLs: [failingURL])

        let result = CleanupManager.clean(
            items: [failingItem, succeedingItem],
            fileClient: CleanupFileClient(
                fileExists: { _ in true },
                isDeletable: { _ in true },
                trashItem: { try recorder.recordOrThrow($0) }
            )
        )

        #expect(result.trashedItems.map(\.url) == [succeedingURL])
        #expect(result.skippedItems.map { $0.item.url } == [failingURL])
        #expect(result.skippedItems.first?.reason == "Trash failed for failing")
        #expect(recorder.urls == [failingURL, succeedingURL])
    }

    @Test func cleanupLiveClientMovesDisposableFileToTrash() throws {
        let fileManager = FileManager.default
        let rootURL = fileManager.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let disposableURL = rootURL.appending(path: "disposable-cleanup-file.txt")

        try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
        try Data("trash me".utf8).write(to: disposableURL)
        defer {
            try? fileManager.removeItem(at: rootURL)
        }

        let result = CleanupManager.clean(
            items: [
                CleanupItem(url: disposableURL, size: 8, modifiedDate: nil)
            ]
        )

        #expect(result.trashedItems.map(\.url) == [disposableURL])
        #expect(result.skippedItems.isEmpty)
        #expect(!fileManager.fileExists(atPath: disposableURL.path))
    }

    @Test @MainActor func cleanupManagerScansCustomCategoriesAndTracksTotals() async throws {
        let fileManager = FileManager.default
        let rootURL = fileManager.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let cacheDirectoryURL = rootURL.appending(path: "CacheBucket", directoryHint: .isDirectory)
        let payloadURL = cacheDirectoryURL.appending(path: "payload.bin")
        let payload = Data(repeating: 0xCD, count: 4096)

        try fileManager.createDirectory(at: cacheDirectoryURL, withIntermediateDirectories: true)
        try payload.write(to: payloadURL)
        defer {
            try? fileManager.removeItem(at: rootURL)
        }

        let manager = CleanupManager(categories: [
            CleanupCategory(
                id: .userCaches,
                title: "Caches",
                subtitle: "Test caches",
                systemImage: "shippingbox",
                paths: [rootURL],
                riskLevel: .safe
            )
        ])

        await manager.scan()

        #expect(!manager.isScanning)
        #expect(manager.lastError == nil)
        #expect(manager.lastScanDate != nil)
        #expect(manager.categories.count == 1)
        #expect(manager.scanResults.count == 1)
        #expect(manager.scanResults.first?.items.first?.url.resolvingSymlinksInPath() == cacheDirectoryURL.resolvingSymlinksInPath())
        #expect(manager.totalReclaimableBytes >= Int64(payload.count))
    }

    @Test @MainActor func cleanupManagerCleanRecordsResultAndRemovesTrashedScanItems() async throws {
        let fileManager = FileManager.default
        let rootURL = fileManager.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let firstURL = rootURL.appending(path: "first.tmp")
        let secondURL = rootURL.appending(path: "second.tmp")
        let recorder = TrashRecorder()

        try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
        try Data("first".utf8).write(to: firstURL)
        try Data("second".utf8).write(to: secondURL)
        defer {
            try? fileManager.removeItem(at: rootURL)
        }

        let manager = CleanupManager(
            fileClient: CleanupFileClient(
                fileExists: { _ in true },
                isDeletable: { $0.resolvingSymlinksInPath() == firstURL.resolvingSymlinksInPath() },
                trashItem: { recorder.record($0) }
            ),
            categories: [
                CleanupCategory(
                    id: .temporaryFiles,
                    title: "Temporary",
                    subtitle: "Test temporary files",
                    systemImage: "clock",
                    paths: [rootURL],
                    riskLevel: .safe
                )
            ]
        )

        await manager.scan()
        await manager.clean(items: manager.scanResults.flatMap(\.items))

        #expect(!manager.isCleaning)
        #expect(manager.lastCleanupResult?.trashedItems.map { $0.url.resolvingSymlinksInPath() } == [firstURL.resolvingSymlinksInPath()])
        #expect(manager.lastCleanupResult?.skippedItems.map { $0.item.url.resolvingSymlinksInPath() } == [secondURL.resolvingSymlinksInPath()])
        #expect(manager.scanResults.first?.items.map { $0.url.resolvingSymlinksInPath() } == [secondURL.resolvingSymlinksInPath()])
        #expect(manager.scanResults.first?.largestItem?.url.resolvingSymlinksInPath() == secondURL.resolvingSymlinksInPath())
        #expect(manager.scanResults.first?.mostRecentModifiedDate == manager.scanResults.first?.items.first?.modifiedDate)
        #expect(manager.totalReclaimableBytes == manager.scanResults.first?.totalBytes)
        #expect(recorder.urls.map { $0.resolvingSymlinksInPath() } == [firstURL.resolvingSymlinksInPath()])
    }

    @Test @MainActor func cleanupManagerCleanHandlesEmptySelection() async {
        let manager = CleanupManager(categories: [])

        await manager.clean(items: [])

        #expect(manager.lastCleanupResult?.trashedItems.isEmpty == true)
        #expect(manager.lastCleanupResult?.skippedItems.isEmpty == true)
        #expect(!manager.isCleaning)
    }

    @Test @MainActor func cleanupManagerClearAllCachesRequiresScanAndOnlyCleansUserCaches() async throws {
        let fileManager = FileManager.default
        let rootURL = fileManager.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let cacheRootURL = rootURL.appending(path: "Caches", directoryHint: .isDirectory)
        let tempRootURL = rootURL.appending(path: "Temporary", directoryHint: .isDirectory)
        let cacheItemURL = cacheRootURL.appending(path: "cache-item")
        let tempItemURL = tempRootURL.appending(path: "temp-item")
        let recorder = TrashRecorder()

        try fileManager.createDirectory(at: cacheRootURL, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: tempRootURL, withIntermediateDirectories: true)
        try Data("cache".utf8).write(to: cacheItemURL)
        try Data("temp".utf8).write(to: tempItemURL)
        defer {
            try? fileManager.removeItem(at: rootURL)
        }

        let manager = CleanupManager(
            fileClient: CleanupFileClient(
                fileExists: { _ in true },
                isDeletable: { _ in true },
                trashItem: { recorder.record($0) }
            ),
            categories: [
                CleanupCategory(
                    id: .userCaches,
                    title: "Caches",
                    subtitle: "Test caches",
                    systemImage: "shippingbox",
                    paths: [cacheRootURL],
                    riskLevel: .safe
                ),
                CleanupCategory(
                    id: .temporaryFiles,
                    title: "Temporary",
                    subtitle: "Test temporary files",
                    systemImage: "clock",
                    paths: [tempRootURL],
                    riskLevel: .safe
                )
            ]
        )

        await manager.clearAllCaches()

        #expect(manager.lastError == "Run a scan before clearing caches.")
        #expect(manager.lastCleanupResult == nil)
        #expect(recorder.urls.isEmpty)
        #expect(fileManager.fileExists(atPath: cacheItemURL.path))
        #expect(fileManager.fileExists(atPath: tempItemURL.path))

        await manager.scan()
        await manager.clearAllCaches()

        #expect(manager.lastCleanupResult?.trashedItems.map { $0.url.resolvingSymlinksInPath() } == [cacheItemURL.resolvingSymlinksInPath()])
        #expect(manager.lastCleanupResult?.skippedItems.isEmpty == true)
        #expect(recorder.urls.map { $0.resolvingSymlinksInPath() } == [cacheItemURL.resolvingSymlinksInPath()])
    }

    @Test func cleanupScanReportsTrashReadErrors() throws {
       let fileManager = FileManager.default
       let rootURL = fileManager.temporaryDirectory
           .appending(path: UUID().uuidString, directoryHint: .isDirectory)

       try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
       defer {
           try? fileManager.removeItem(at: rootURL)
       }

       let category = CleanupCategory(
           id: .trash,
           title: "Trash",
           subtitle: "Test trash",
           systemImage: "trash",
           paths: [rootURL],
           riskLevel: .review
       )
       let fileClient = CleanupFileClient(
           contentsOfDirectory: { _ in
               throw CocoaError(.fileReadNoPermission)
           }
       )

       let result = try CleanupManager.scan(category: category, fileClient: fileClient)

       #expect(result.itemCount == 0)
       #expect(result.accessError?.contains("permission") == true)
    }

    @Test func cleanupScanTreatsReadableEmptyTrashAsEmpty() throws {
       let fileManager = FileManager.default
       let rootURL = fileManager.temporaryDirectory
           .appending(path: UUID().uuidString, directoryHint: .isDirectory)

       try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
       defer {
           try? fileManager.removeItem(at: rootURL)
       }

       let category = CleanupCategory(
           id: .trash,
           title: "Trash",
           subtitle: "Test trash",
           systemImage: "trash",
           paths: [rootURL],
           riskLevel: .review
       )

       let result = try CleanupManager.scan(category: category)

       #expect(result.itemCount == 0)
       #expect(result.accessError == nil)
    }

    @Test @MainActor func cleanupManagerDefaultCategoriesSelectExpectedPaths() {
        let manager = CleanupManager()
        let categoryIDs = manager.categories.map(\.id)

        #expect(categoryIDs == CleanupCategoryID.allCases)
        #expect(manager.categories.first?.paths.first?.lastPathComponent == "Caches")
        #expect(manager.categories.contains { $0.id == .temporaryFiles && $0.paths.count == 2 })
        #expect(manager.categories.contains { $0.id == .trash && $0.riskLevel == .review })
    }

    @Test func cleanupCatalogDefaultCategoriesStayInModelOrder() {
        let categories = CleanupCatalog.defaultCategories()

        #expect(categories.map(\.id) == CleanupCategoryID.allCases)
        #expect(categories.first?.paths.first?.lastPathComponent == "Caches")
        #expect(categories.contains { $0.id == .temporaryFiles && $0.paths.count == 2 })
        #expect(categories.contains { $0.id == .trash && $0.riskLevel == .review })
    }

    @Test func mouseDeviceStoreRoundTripsDeviceSettings() throws {
        let suiteName = "MouseDeviceStoreTests-\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let store = MouseDeviceStore(userDefaults: userDefaults)
        let device = makeMouseDevice(
            button4Enabled: false,
            button5Enabled: true,
            button4Action: .middleClick,
            button5Action: .back
        )

        store.save([device.id: device])
        let loadedDevice = store.load()?[device.id]

        #expect(loadedDevice?.id == device.id)
        #expect(loadedDevice?.name == device.name)
        #expect(loadedDevice?.vendorID == device.vendorID)
        #expect(loadedDevice?.productID == device.productID)
        #expect(loadedDevice?.button4Enabled == device.button4Enabled)
        #expect(loadedDevice?.button5Enabled == device.button5Enabled)
        #expect(loadedDevice?.button4Action == device.button4Action)
        #expect(loadedDevice?.button5Action == device.button5Action)
    }

    @Test func mouseManagerNaturalScrollTogglePersistsAndControlsExternalMouseReversal() throws {
        let suiteName = "MouseManagerNaturalScrollTests-\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let manager = makeMouseManager(userDefaults: userDefaults)
        let device = makeMouseDevice()

        #expect(manager.naturalScrollEnabled)
        #expect(!manager.shouldReverseScroll())

        manager.setDetectedDevices([device])
        #expect(!manager.shouldReverseScroll())

        manager.naturalScrollEnabled = false
        #expect(!manager.naturalScrollEnabled)
        #expect(manager.shouldReverseScroll())
        #expect(!userDefaults.bool(forKey: MouseManager.DefaultsKey.naturalScrollEnabled))

        let reloadedManager = makeMouseManager(userDefaults: userDefaults)
        reloadedManager.setDetectedDevices([device])
        #expect(!reloadedManager.naturalScrollEnabled)
        #expect(reloadedManager.shouldReverseScroll())
    }

    @Test func mouseManagerButtonSettingsAndActionsPersistPerDevice() throws {
        let suiteName = "MouseManagerButtonSettingsTests-\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let manager = makeMouseManager(userDefaults: userDefaults)
        let device = makeMouseDevice()

        manager.addDevice(device)
        manager.updateButtonSettings(for: device.id, buttonType: .button4, enabled: false)
        manager.updateButtonSettings(for: device.id, buttonType: .button5, enabled: false)
        manager.updateButtonAction(for: device.id, buttonType: .button4, action: .middleClick)
        manager.updateButtonAction(for: device.id, buttonType: .button5, action: .none)
        manager.mouseButtonsEnabled = false

        let updatedDevice = try #require(manager.deviceSettings[device.id])
        #expect(!updatedDevice.button4Enabled)
        #expect(!updatedDevice.button5Enabled)
        #expect(updatedDevice.button4Action == .middleClick)
        #expect(updatedDevice.button5Action == .none)
        #expect(!manager.mouseButtonsEnabled)
        #expect(!userDefaults.bool(forKey: MouseManager.DefaultsKey.mouseButtonsEnabled))

        let reloadedManager = makeMouseManager(userDefaults: userDefaults)
        let reloadedDevice = try #require(reloadedManager.deviceSettings[device.id])
        #expect(!reloadedDevice.button4Enabled)
        #expect(!reloadedDevice.button5Enabled)
        #expect(reloadedDevice.button4Action == .middleClick)
        #expect(reloadedDevice.button5Action == .none)
        #expect(!reloadedManager.mouseButtonsEnabled)
    }

    @Test func keyboardDebounceFilterSuppressesFastDuplicateKeyDowns() throws {
        var filter = KeyboardDebounceFilter()
        let debounceNanoseconds: UInt64 = 45_000_000

        let firstAWasSuppressed = filter.shouldSuppressKeyDown(
            keyCode: 0,
            timestamp: 1_000_000_000,
            debounceNanoseconds: debounceNanoseconds
        )
        let bouncedAWasSuppressed = filter.shouldSuppressKeyDown(
            keyCode: 0,
            timestamp: 1_020_000_000,
            debounceNanoseconds: debounceNanoseconds
        )
        let laterAWasSuppressed = filter.shouldSuppressKeyDown(
            keyCode: 0,
            timestamp: 1_060_000_000,
            debounceNanoseconds: debounceNanoseconds
        )
        let fastSWasSuppressed = filter.shouldSuppressKeyDown(
            keyCode: 1,
            timestamp: 1_070_000_000,
            debounceNanoseconds: debounceNanoseconds
        )

        #expect(!firstAWasSuppressed)
        #expect(bouncedAWasSuppressed)
        #expect(!laterAWasSuppressed)
        #expect(!fastSWasSuppressed)
    }

    @Test func keyboardDebounceFilterAllowsAutorepeatEvents() throws {
        var filter = KeyboardDebounceFilter()
        let debounceNanoseconds: UInt64 = 45_000_000

        let firstAWasSuppressed = filter.shouldSuppressKeyDown(
            keyCode: 0,
            timestamp: 1_000_000_000,
            debounceNanoseconds: debounceNanoseconds
        )
        let repeatAWasSuppressed = filter.shouldSuppressKeyDown(
            keyCode: 0,
            timestamp: 1_020_000_000,
            isAutorepeat: true,
            debounceNanoseconds: debounceNanoseconds
        )
        let laterAWasSuppressed = filter.shouldSuppressKeyDown(
            keyCode: 0,
            timestamp: 1_060_000_000,
            debounceNanoseconds: debounceNanoseconds
        )

        #expect(!firstAWasSuppressed)
        #expect(!repeatAWasSuppressed)
        #expect(!laterAWasSuppressed)
    }

    @Test func keyboardDebounceFilterAllowsHeldKeyRepeatEvents() throws {
        var filter = KeyboardDebounceFilter()
        let debounceNanoseconds: UInt64 = 45_000_000

        let firstAWasSuppressed = filter.shouldSuppressKeyDown(
            keyCode: 0,
            timestamp: 1_000_000_000,
            debounceNanoseconds: debounceNanoseconds
        )
        let firstRepeatAWasSuppressed = filter.shouldSuppressKeyDown(
            keyCode: 0,
            timestamp: 1_500_000_000,
            isAutorepeat: true,
            debounceNanoseconds: debounceNanoseconds
        )
        let nextRepeatAWasSuppressed = filter.shouldSuppressKeyDown(
            keyCode: 0,
            timestamp: 1_520_000_000,
            isAutorepeat: true,
            debounceNanoseconds: debounceNanoseconds
        )

        #expect(!firstAWasSuppressed)
        #expect(!firstRepeatAWasSuppressed)
        #expect(!nextRepeatAWasSuppressed)

        let nextPressAWasSuppressed = filter.shouldSuppressKeyDown(
            keyCode: 0,
            timestamp: 1_600_000_000,
            debounceNanoseconds: debounceNanoseconds
        )

        #expect(!nextPressAWasSuppressed)
    }

    @Test func keyboardDebounceFilterAllowsFastRepressAfterRelease() throws {
        var filter = KeyboardDebounceFilter()
        let debounceNanoseconds: UInt64 = 45_000_000

        _ = filter.shouldSuppressKeyDown(
            keyCode: 0,
            timestamp: 1_000_000_000,
            debounceNanoseconds: debounceNanoseconds
        )
        _ = filter.shouldSuppressKeyDown(
            keyCode: 0,
            timestamp: 1_500_000_000,
            isAutorepeat: true,
            debounceNanoseconds: debounceNanoseconds
        )

        let nextPressAWasSuppressed = filter.shouldSuppressKeyDown(
            keyCode: 0,
            timestamp: 1_520_000_000,
            debounceNanoseconds: debounceNanoseconds
        )

        #expect(!nextPressAWasSuppressed)
    }

    @Test func keyboardDebounceFilterAllowsDifferentKeysDuringRepeat() throws {
        var filter = KeyboardDebounceFilter()
        let debounceNanoseconds: UInt64 = 45_000_000

        let firstAWasSuppressed = filter.shouldSuppressKeyDown(
            keyCode: 0,
            timestamp: 1_000_000_000,
            debounceNanoseconds: debounceNanoseconds
        )
        let firstRepeatAWasSuppressed = filter.shouldSuppressKeyDown(
            keyCode: 0,
            timestamp: 1_500_000_000,
            isAutorepeat: true,
            debounceNanoseconds: debounceNanoseconds
        )
        let fastSWasSuppressed = filter.shouldSuppressKeyDown(
            keyCode: 1,
            timestamp: 1_520_000_000,
            debounceNanoseconds: debounceNanoseconds
        )

        #expect(!firstAWasSuppressed)
        #expect(!firstRepeatAWasSuppressed)
        #expect(!fastSWasSuppressed)
    }

    @Test func keyboardDebounceFilterAllowsLaterPressesAfterAutorepeat() throws {
        var filter = KeyboardDebounceFilter()
        let debounceNanoseconds: UInt64 = 45_000_000

        let firstAWasSuppressed = filter.shouldSuppressKeyDown(
            keyCode: 0,
            timestamp: 1_000_000_000,
            debounceNanoseconds: debounceNanoseconds
        )
        let repeatAWasSuppressed = filter.shouldSuppressKeyDown(
            keyCode: 0,
            timestamp: 1_020_000_000,
            isAutorepeat: true,
            debounceNanoseconds: debounceNanoseconds
        )
        let laterAWasSuppressed = filter.shouldSuppressKeyDown(
            keyCode: 0,
            timestamp: 1_060_000_000,
            debounceNanoseconds: debounceNanoseconds
        )

        #expect(!firstAWasSuppressed)
        #expect(!repeatAWasSuppressed)
        #expect(!laterAWasSuppressed)
    }

    @Test func keyboardDebounceFilterPersistsEnabledStateAndDebounceWindow() throws {
        let suiteName = "KeyboardDebounceFilterPersistenceTests-\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let manager = makeKeyboardManager(userDefaults: userDefaults)
        manager.keyboardDebounceEnabled = true
        manager.keyboardDebounceDelayMilliseconds = 30

        let reloadedManager = makeKeyboardManager(userDefaults: userDefaults)

        #expect(reloadedManager.keyboardDebounceEnabled)
        #expect(reloadedManager.keyboardDebounceDelayMilliseconds == 30)
    }

    @Test func keyboardDebounceFilterDebounceWindowIsClamped() throws {
        let suiteName = "KeyboardDebounceFilterClampTests-\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let manager = makeKeyboardManager(userDefaults: userDefaults)

        manager.keyboardDebounceDelayMilliseconds = 1
        #expect(manager.keyboardDebounceDelayMilliseconds == 5)

        manager.keyboardDebounceDelayMilliseconds = 250
        #expect(manager.keyboardDebounceDelayMilliseconds == 100)
    }

    @Test func mouseManagerAppliesPersistedDeviceSettingsWhenDevicesAreDetectedAfterInit() throws {
        let suiteName = "MouseManagerDetectedDeviceSettingsTests-\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let persistedDevice = makeMouseDevice(
            button4Enabled: false,
            button5Enabled: false,
            button4Action: .middleClick,
            button5Action: .none
        )
        let store = MouseDeviceStore(userDefaults: userDefaults)
        store.save([persistedDevice.id: persistedDevice])

        let manager = makeMouseManager(userDefaults: userDefaults)
        manager.setDetectedDevices([makeMouseDevice()])

        let detectedDevice = try #require(manager.connectedDevices.first)
        #expect(detectedDevice.id == persistedDevice.id)
        #expect(!detectedDevice.button4Enabled)
        #expect(!detectedDevice.button5Enabled)
        #expect(detectedDevice.button4Action == .middleClick)
        #expect(detectedDevice.button5Action == .none)
    }

    @Test func mouseManagerAllowsButtonConfigurationForNewDevicesDetectedAtLaunch() throws {
        let suiteName = "MouseManagerLaunchDetectedDeviceTests-\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let manager = makeMouseManager(userDefaults: userDefaults)
        let device = makeMouseDevice()

        // Initial detection at launch is the only path that populates
        // connectedDevices without going through addDevice.
        manager.setDetectedDevices([device])

        #expect(manager.deviceSettings[device.id] != nil)

        manager.updateButtonSettings(for: device.id, buttonType: .button4, enabled: false)
        manager.updateButtonAction(for: device.id, buttonType: .button5, action: .middleClick)

        let updatedDevice = try #require(manager.deviceSettings[device.id])
        #expect(!updatedDevice.button4Enabled)
        #expect(updatedDevice.button5Action == .middleClick)

        let connectedDevice = try #require(manager.connectedDevices.first)
        #expect(!connectedDevice.button4Enabled)
        #expect(connectedDevice.button5Action == .middleClick)

        let reloadedManager = makeMouseManager(userDefaults: userDefaults)
        let persistedDevice = try #require(reloadedManager.deviceSettings[device.id])
        #expect(!persistedDevice.button4Enabled)
        #expect(persistedDevice.button5Action == .middleClick)
    }

    @Test func mouseManagerKeepsPersistedDeviceSettingsAfterDisconnect() throws {
        let suiteName = "MouseManagerDisconnectedDeviceSettingsTests-\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let manager = makeMouseManager(userDefaults: userDefaults)
        let device = makeMouseDevice()

        manager.addDevice(device)
        manager.addDevice(makeMouseDevice(id: "999-888-location-777"))
        manager.updateButtonSettings(for: device.id, buttonType: .button5, enabled: false)
        manager.updateButtonAction(for: device.id, buttonType: .button4, action: .middleClick)
        manager.removeDevice(withID: "999-888-location-777")

        #expect(manager.connectedDevices.map(\.id) == [device.id])

        manager.removeDevice(withID: device.id)

        #expect(manager.connectedDevices.isEmpty)

        manager.addDevice(device)

        let reconnectedDevice = try #require(manager.connectedDevices.first)
        #expect(!reconnectedDevice.button5Enabled)
        #expect(reconnectedDevice.button4Action == .middleClick)

        let reloadedManager = makeMouseManager(userDefaults: userDefaults)
        let persistedDevice = try #require(reloadedManager.deviceSettings[device.id])
        #expect(!persistedDevice.button5Enabled)
        #expect(persistedDevice.button4Action == .middleClick)
    }

    @Test func mouseManagerRemoveDeviceByIDDropsMatchingDeviceAndIgnoresUnknownID() throws {
        let suiteName = "MouseManagerRemoveDeviceByIDTests-\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let manager = makeMouseManager(userDefaults: userDefaults)
        let device = makeMouseDevice()
        manager.addDevice(device)

        // Removing an ID that was never added is a no-op.
        manager.removeDevice(withID: "not-a-connected-device")
        #expect(manager.connectedDevices.map(\.id) == [device.id])
        #expect(manager.isAnyExternalMouseConnected)

        manager.removeDevice(withID: device.id)
        #expect(manager.connectedDevices.isEmpty)
        #expect(!manager.isAnyExternalMouseConnected)
    }

    @Test func scrollReversalPolicyReversesDiscreteWheelDeltas() {
        let descriptor = makeScrollEventDescriptor(vertical: 3, horizontal: -2)

        let reversal = ScrollReversalPolicy.reversal(for: descriptor)

        #expect(reversal?.deltas == ScrollWheelDeltas(vertical: -3, horizontal: 2))
        #expect(reversal?.pointDeltas == nil)
    }

    @Test func scrollReversalPolicyReversesPointDeltasWhenPresent() {
        let descriptor = makeScrollEventDescriptor(
            vertical: 1,
            horizontal: 0,
            pointVertical: 10,
            pointHorizontal: -4
        )

        let reversal = ScrollReversalPolicy.reversal(for: descriptor)

        #expect(reversal?.deltas == ScrollWheelDeltas(vertical: -1, horizontal: 0))
        #expect(reversal?.pointDeltas == ScrollWheelDeltas(vertical: -10, horizontal: 4))
    }

    @Test func scrollReversalPolicySkipsTrackpadPhases() {
        let scrollPhase = makeScrollEventDescriptor(vertical: 3, horizontal: 0, scrollPhase: 1)
        let momentumPhase = makeScrollEventDescriptor(vertical: 3, horizontal: 0, momentumPhase: 1)

        #expect(ScrollReversalPolicy.reversal(for: scrollPhase) == nil)
        #expect(ScrollReversalPolicy.reversal(for: momentumPhase) == nil)
    }

    @Test func scrollReversalPolicySkipsSubWheelSizedDeltas() {
        // Whole-number, but smaller than one wheel click.
        let tinyDelta = makeScrollEventDescriptor(vertical: 0, horizontal: 0)

        #expect(ScrollReversalPolicy.reversal(for: tinyDelta) == nil)
    }

    @Test func scrollReversalPolicySkipsFractionalTrackpadDeltas() {
        let fractional = makeScrollEventDescriptor(vertical: 3.5, horizontal: 2.25)

        #expect(ScrollReversalPolicy.reversal(for: fractional) == nil)
    }

    @Test func scrollEventDescriptorReadsVerticalDeltaFromAxis1() throws {
        let event = try #require(makeScrollEvent(axis1: 3, axis2: -2))

        let descriptor = event.scrollEventDescriptor

        #expect(descriptor.deltas == ScrollWheelDeltas(vertical: 3, horizontal: -2))
    }

    @Test func reverseScrollIfNeededFlipsWheelEventInPlace() throws {
        let event = try #require(makeScrollEvent(axis1: 3, axis2: -2))

        reverseScrollIfNeeded(event)

        #expect(event.getDoubleValueField(.scrollWheelEventDeltaAxis1) == -3)
        #expect(event.getDoubleValueField(.scrollWheelEventDeltaAxis2) == 2)
    }

    @Test func reverseScrollIfNeededSkipsPointDeltasWhenEventCarriesNone() throws {
        let event = try #require(makeScrollEvent(axis1: 3, axis2: 0))
        event.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: 0)
        event.setDoubleValueField(.scrollWheelEventPointDeltaAxis2, value: 0)
        #expect(event.scrollEventDescriptor.pointDeltas.isZero)

        reverseScrollIfNeeded(event)

        // CoreGraphics re-derives the point deltas from the line deltas, so only
        // the line deltas are ours to assert on here.
        #expect(event.getDoubleValueField(.scrollWheelEventDeltaAxis1) == -3)
    }

    @Test func reverseScrollIfNeededLeavesTrackpadEventUntouched() throws {
        let event = try #require(makeScrollEvent(axis1: 3, axis2: 0))
        event.setIntegerValueField(.scrollWheelEventScrollPhase, value: 1)

        reverseScrollIfNeeded(event)

        #expect(event.getDoubleValueField(.scrollWheelEventDeltaAxis1) == 3)
    }

    @Test func keyboardManagerSuppressesEveryEventWhileBlocked() throws {
        let suiteName = "KeyboardManagerBlockedTests-\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let manager = makeKeyboardManager(userDefaults: userDefaults)
        manager.keyboardBlocked = true
        let event = try #require(makeKeyboardEvent(keyDown: false))

        #expect(manager.shouldSuppressKeyboardEvent(event, type: .keyUp))
    }

    @Test func keyboardManagerAllowsEventsWhenDebounceDisabled() throws {
        let suiteName = "KeyboardManagerDebounceOffTests-\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let manager = makeKeyboardManager(userDefaults: userDefaults)
        let event = try #require(makeKeyboardEvent(keyDown: true))

        #expect(!manager.shouldSuppressKeyboardEvent(event, type: .keyDown))
    }

    @Test func keyboardManagerDebouncesRepeatedKeyDownsButIgnoresKeyUps() throws {
        let suiteName = "KeyboardManagerDebounceTests-\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let manager = makeKeyboardManager(userDefaults: userDefaults)
        manager.keyboardDebounceEnabled = true
        manager.keyboardDebounceDelayMilliseconds = 45

        let firstPress = try #require(makeKeyboardEvent(keyDown: true, timestamp: 1_000_000_000))
        #expect(!manager.shouldSuppressKeyboardEvent(firstPress, type: .keyDown))

        // A key up never consults the debounce filter, even inside the window.
        let release = try #require(makeKeyboardEvent(keyDown: false, timestamp: 1_005_000_000))
        #expect(!manager.shouldSuppressKeyboardEvent(release, type: .keyUp))

        // A second press 10ms later is chatter and gets suppressed.
        let bounce = try #require(makeKeyboardEvent(keyDown: true, timestamp: 1_010_000_000))
        #expect(manager.shouldSuppressKeyboardEvent(bounce, type: .keyDown))
    }

    @Test func cleanupRunResultComputedPropertiesSummarizeItems() {
        let moved = CleanupItem(url: URL(filePath: "/tmp/moved"), size: 10, modifiedDate: nil)
        let skipped = CleanupItem(url: URL(filePath: "/tmp/skipped"), size: 20, modifiedDate: nil)
        let emptyResult = CleanupRunResult(trashedItems: [], skippedItems: [])
        let result = CleanupRunResult(
            trashedItems: [moved],
            skippedItems: [
                CleanupSkippedItem(item: skipped, reason: "Nope")
            ]
        )

        #expect(!emptyResult.didTrashAnyItems)
        #expect(result.didTrashAnyItems)
        #expect(result.trashedBytes == 10)
        #expect(result.skippedBytes == 20)
        #expect(result.skippedItems.first?.id == skipped.url)
    }

    @Test func cleanupScanResultPreviewDetailsSummarizeCandidates() {
        let olderDate = Date(timeIntervalSince1970: 1_000)
        let newerDate = Date(timeIntervalSince1970: 2_000)
        let smallItem = CleanupItem(url: URL(filePath: "/tmp/small"), size: 10, modifiedDate: newerDate)
        let mediumItem = CleanupItem(url: URL(filePath: "/tmp/medium"), size: 20, modifiedDate: nil)
        let largeItem = CleanupItem(url: URL(filePath: "/tmp/large"), size: 30, modifiedDate: olderDate)
        let category = CleanupCategory(
            id: .temporaryFiles,
            title: "Temporary",
            subtitle: "Temporary fixtures",
            systemImage: "clock",
            paths: [URL(filePath: "/tmp")],
            riskLevel: .safe
        )
        let scanResult = CleanupScanResult(
            category: category,
            totalBytes: 60,
            itemCount: 3,
            items: [smallItem, mediumItem, largeItem],
            accessError: nil
        )

        #expect(scanResult.largestItem?.url == largeItem.url)
        #expect(scanResult.mostRecentModifiedDate == newerDate)
    }

    @Test @MainActor func cleanupScanSummaryHandlesEmptyAndUndatedItems() {
        let category = CleanupCatalog.defaultCategories()[0]
        let undated = CleanupItem(url: URL(filePath: "/tmp/undated"), size: 10, modifiedDate: nil)
        for items in [[undated], []] {
            let result = CleanupScanResult(category: category, totalBytes: items.reduce(0) { $0 + $1.size }, itemCount: items.count, items: items, accessError: nil)
            #expect(result.largestItem?.url == items.first?.url)
            #expect(result.mostRecentModifiedDate == nil)
        }
    }

    @Test @MainActor func cleanupByteFormattingMatchesConfiguredFormatterAcrossRepeatedCalls() {
        let reference = ByteCountFormatter()
        reference.allowedUnits = [.useBytes, .useKB, .useMB, .useGB, .useTB]
        reference.countStyle = .file
        reference.includesUnit = true
        reference.isAdaptive = true
        for bytes: Int64 in [0, 1, 1024, 5_000_000, 1_000_000_000_000, 1024, 0] {
            #expect(ByteCountFormatter.cleanupString(fromByteCount: bytes) == reference.string(fromByteCount: bytes))
        }
    }

    @Test func cleanupModelIdentifiersAndRiskDescriptionsAreStable() {
        let item = CleanupItem(url: URL(filePath: "/tmp/model-item"), size: 1, modifiedDate: nil)
        let category = CleanupCategory(
            id: .logs,
            title: "Logs",
            subtitle: "Diagnostic logs",
            systemImage: "doc.text",
            paths: [URL(filePath: "/tmp/logs")],
            riskLevel: .review
        )
        let scanResult = CleanupScanResult(
            category: category,
            totalBytes: item.size,
            itemCount: 1,
            items: [item],
            accessError: nil
        )

        #expect(CleanupCategoryID.logs.id == "logs")
        #expect(CleanupRiskLevel.safe.description == "Usually safe to remove and commonly recreated by apps.")
        #expect(CleanupRiskLevel.review.description == "Worth reviewing before cleanup because contents can be useful.")
        #expect(item.id == item.url)
        #expect(scanResult.id == .logs)
    }

    @Test func thermalMenuBarFormattingHandlesUsageTemperaturesPartialAndStaleReadings() {
        let now = Date(timeIntervalSince1970: 10_000)
        let freshDate = now.addingTimeInterval(-5)
        let staleDate = now.addingTimeInterval(-60)

        let fullReading = ThermalReading(
            cpuUsagePercent: 18.4,
            gpuUsagePercent: 12.6,
            memoryUsagePercent: 64.2,
            memoryUsedBytes: 15_400_000_000,
            memoryTotalBytes: 24_000_000_000,
            cpuCelsius: 60.6,
            gpuCelsius: 54.2,
            lastUpdated: freshDate,
            status: .available,
            lastError: nil
        )
        #expect(ThermalManager.menuBarTitle(for: fullReading, now: now) == "CPU 18% 61°C  GPU 13% 54°C  MEM 64%")
        #expect(ThermalManager.menuBarTitle(for: fullReading, includeUsage: true, includeTemperatures: false, now: now) == "CPU 18%  GPU 13%  MEM 64%")
        #expect(ThermalManager.menuBarTitle(for: fullReading, includeUsage: false, includeTemperatures: true, now: now) == "CPU 61°C  GPU 54°C")

        #expect(ThermalManager.menuBarTitle(
            for: ThermalReading(cpuCelsius: 60.4, gpuCelsius: nil, lastUpdated: freshDate, status: .available, lastError: nil),
            includeUsage: false,
            includeTemperatures: true,
            now: now
        ) == "CPU 60°C")
        #expect(ThermalManager.menuBarTitle(
            for: ThermalReading(cpuCelsius: nil, gpuCelsius: 54.6, lastUpdated: freshDate, status: .available, lastError: nil),
            includeUsage: false,
            includeTemperatures: true,
            now: now
        ) == "GPU 55°C")
        #expect(ThermalManager.menuBarTitle(
            for: ThermalReading(lastUpdated: now, status: .unavailable, lastError: nil),
            includeUsage: true,
            includeTemperatures: true,
            now: now
        ) == "Stats --")
        #expect(ThermalManager.menuBarTitle(
            for: ThermalReading(lastUpdated: now, status: .unavailable, lastError: nil),
            includeUsage: false,
            includeTemperatures: true,
            now: now
        ) == "Temp --")
        #expect(ThermalManager.menuBarTitle(
            for: fullReading,
            now: staleDate.addingTimeInterval(120)
        ) == "Stats --")
        #expect(ThermalManager.menuBarTitle(
            for: ThermalReading(cpuCelsius: 60.6, gpuCelsius: 54.2, lastUpdated: staleDate, status: .available, lastError: nil),
            includeUsage: false,
            includeTemperatures: true,
            now: now
        ) == "Temp --")
    }

    @Test func systemMetricsDecoderComputesCPUUsageDeltasAndClamps() {
        let previous = CPUTickSample(user: 100, system: 50, idle: 350, nice: 0)
        let current = CPUTickSample(user: 160, system: 70, idle: 470, nice: 20)
        // Active deltas: 60 + 20 + 20 = 100; idle delta = 120; total = 220.
        let usage = SystemMetricsDecoder.cpuUsagePercent(previous: previous, current: current)
        #expect(usage != nil)
        #expect(abs((usage ?? 0) - (100.0 / 220.0 * 100.0)) < 0.01)

        // Wraparound on 32-bit counters still computes valid deltas.
        let wrapped = SystemMetricsDecoder.cpuUsagePercent(
            previous: CPUTickSample(user: UInt32.max - 9, system: 10, idle: 100, nice: 0),
            current: CPUTickSample(user: 10, system: 10, idle: 180, nice: 0)
        )
        #expect(wrapped == 20.0)

        // Zero total delta returns nil.
        #expect(SystemMetricsDecoder.cpuUsagePercent(previous: previous, current: previous) == nil)
    }

    @Test func systemMetricsDecoderComputesMemoryUsageSnapshots() {
        let snapshot = SystemMetricsDecoder.memoryUsage(
            counts: VMPageCounts(internalPages: 1_000, purgeablePages: 200, wiredPages: 400, compressedPages: 300),
            pageSize: 16_384,
            totalPhysicalMemory: 3_000 * 16_384
        )
        // (1000 - 200) + 400 + 300 = 1500 / 3000 = 50%
        #expect(snapshot?.usedBytes == 1_500 * 16_384)
        #expect(snapshot?.totalBytes == 3_000 * 16_384)
        #expect(snapshot?.percent == 50.0)

        // Purgeable > internal safely clamps app pages to 0; overflow clamps to physical memory.
        let clamped = SystemMetricsDecoder.memoryUsage(
            counts: VMPageCounts(internalPages: 10, purgeablePages: 50, wiredPages: 5_000, compressedPages: 0),
            pageSize: 16_384,
            totalPhysicalMemory: 2_000 * 16_384
        )
        #expect(clamped?.usedBytes == 2_000 * 16_384)
        #expect(clamped?.percent == 100.0)

        #expect(SystemMetricsDecoder.memoryUsage(
            counts: VMPageCounts(internalPages: 10, purgeablePages: 0, wiredPages: 10, compressedPages: 0),
            pageSize: 0,
            totalPhysicalMemory: 1_024
        ) == nil)
        #expect(SystemMetricsDecoder.memoryUsage(
            counts: VMPageCounts(internalPages: 10, purgeablePages: 0, wiredPages: 10, compressedPages: 0),
            pageSize: 16_384,
            totalPhysicalMemory: 0
        ) == nil)
        #expect(MemoryUsageSnapshot(usedBytes: 512, totalBytes: 0).percent == nil)
    }

    @Test func systemMetricsDecoderExtractsAndClampsGPUUtilization() {
        #expect(SystemMetricsDecoder.gpuUsagePercent(from: ["Device Utilization %": NSNumber(value: 42)]) == 42.0)
        #expect(SystemMetricsDecoder.gpuUsagePercent(from: ["Renderer Utilization %": 33.5]) == 33.5)
        #expect(SystemMetricsDecoder.gpuUsagePercent(from: ["Tiler Utilization %": 18]) == 18.0)
        #expect(SystemMetricsDecoder.gpuUsagePercent(from: ["Device Utilization %": 150]) == 100.0)
        #expect(SystemMetricsDecoder.gpuUsagePercent(from: ["Device Utilization %": -5]) == 0.0)
        #expect(SystemMetricsDecoder.gpuUsagePercent(from: ["Device Utilization %": NSNumber(value: true)]) == nil)
        #expect(SystemMetricsDecoder.gpuUsagePercent(from: ["Device Utilization %": "bad"]) == nil)
        #expect(SystemMetricsDecoder.gpuUsagePercent(from: ["Device Utilization %": Double.nan]) == nil)

        let maxGPU = SystemMetricsDecoder.maximumGPUUsagePercent(from: [
            ["Renderer Utilization %": 12],
            ["Device Utilization %": 67],
            ["Other": 99]
        ])
        #expect(maxGPU == 67.0)
    }

    @Test func thermalSensorClientCombinesUsageAndTemperatureResults() throws {
        let usage = SystemUsageMetrics(
            cpuUsagePercent: 25,
            gpuUsagePercent: 10,
            memoryUsage: MemoryUsageSnapshot(usedBytes: 8_000_000_000, totalBytes: 16_000_000_000)
        )
        let timestamp = Date(timeIntervalSince1970: 1_234)

        let combined = try ThermalSensorClient.combineReading(
            usage: usage,
            temperatureResult: .success(ThermalReading(cpuCelsius: 55, gpuCelsius: 48, lastUpdated: timestamp, status: .available, lastError: nil)),
            timestamp: timestamp
        )
        #expect(combined.status == .available)
        #expect(combined.cpuUsagePercent == 25)
        #expect(combined.memoryUsagePercent == 50)
        #expect(combined.cpuCelsius == 55)
        #expect(combined.gpuCelsius == 48)
        #expect(combined.lastError == nil)

        // Failing SMC still yields available usage metrics alongside a non-fatal error note.
        let usageWithSMCError = try ThermalSensorClient.combineReading(
            usage: usage,
            temperatureResult: .failure(ThermalSensorError.serviceUnavailable),
            timestamp: timestamp
        )
        #expect(usageWithSMCError.status == .available)
        #expect(usageWithSMCError.cpuUsagePercent == 25)
        #expect(usageWithSMCError.cpuCelsius == nil)
        #expect(usageWithSMCError.lastError == ThermalSensorError.serviceUnavailable.errorDescription)

        // When no usage metrics exist and SMC throws, the error propagates.
        #expect(throws: ThermalSensorError.serviceUnavailable) {
            try ThermalSensorClient.combineReading(
                usage: nil,
                temperatureResult: .failure(ThermalSensorError.serviceUnavailable),
                timestamp: timestamp
            )
        }

        // Empty usage-only snapshot reports unavailable.
        let unavailableUsage = try ThermalSensorClient.combineReading(
            usage: SystemUsageMetrics(cpuUsagePercent: nil, gpuUsagePercent: nil, memoryUsage: nil),
            temperatureResult: nil,
            timestamp: timestamp
        )
        #expect(unavailableUsage.status == .unavailable)
    }

    @Test @MainActor func thermalManagerRefreshUsesMockSensorClient() async {
        let expectedReading = ThermalReading(
            cpuUsagePercent: 22,
            gpuUsagePercent: 15,
            memoryUsagePercent: 58,
            cpuCelsius: 63.2,
            gpuCelsius: 55.8,
            lastUpdated: Date(timeIntervalSince1970: 1_000),
            status: .available,
            lastError: nil
        )
        let manager = ThermalManager(
            sensorClient: .mock { expectedReading },
            userDefaults: makeIsolatedUserDefaults(),
            startsPolling: false
        )

        await manager.refresh()

        #expect(manager.reading == expectedReading)
        #expect(manager.menuBarTitle == "Support Tools")
    }

    @Test @MainActor func thermalManagerRefreshReportsSensorErrorsAndPreservesPriorMetrics() async {
        let flag = RefreshFlag()
        let initialDate = Date()
        let manager = ThermalManager(
            sensorClient: .mock {
                if await flag.shouldThrow {
                    throw ThermalSensorError.serviceUnavailable
                }
                return ThermalReading(
                    cpuUsagePercent: 30,
                    gpuUsagePercent: 12,
                    memoryUsagePercent: 55,
                    cpuCelsius: 61,
                    gpuCelsius: 52,
                    lastUpdated: initialDate,
                    status: .available,
                    lastError: nil
                )
            },
            userDefaults: makeIsolatedUserDefaults(),
            startsPolling: false
        )
        manager.showSystemStatsInMenuBar = true

        // First error with no prior reading produces empty failed state.
        await flag.setShouldThrow(true)
        await manager.refresh()
        #expect(manager.reading.cpuCelsius == nil)
        #expect(manager.reading.status == .failed("Temperature sensors are unavailable on this Mac."))
        #expect(manager.reading.lastError == "Temperature sensors are unavailable on this Mac.")
        #expect(manager.statusDescription == "System metrics refresh failed")

        // Successful reading followed by transient error keeps prior metrics until staleInterval expires.
        await flag.setShouldThrow(false)
        await manager.refresh()
        await flag.setShouldThrow(true)
        await manager.refresh()
        #expect(manager.reading.cpuUsagePercent == 30)
        #expect(manager.reading.cpuCelsius == 61)
        #expect(manager.reading.status == .failed("Temperature sensors are unavailable on this Mac."))
        #expect(manager.menuBarTitle == "CPU 30% 61°C  GPU 12% 52°C  MEM 55%")
        #expect(manager.statusDescription(now: initialDate.addingTimeInterval(ThermalManager.staleInterval + 10)) == "System metrics stale")
    }

    @Test @MainActor func thermalManagerInitDoesNotTriggerPollingOrWriteDefaults() async throws {
        let suiteName = "macos-support-tools-init-tests-\(UUID().uuidString)"
        let userDefaults = UserDefaults(suiteName: suiteName)!
        userDefaults.removePersistentDomain(forName: suiteName)
        defer { userDefaults.removePersistentDomain(forName: suiteName) }

        let counter = RefreshCounter()
        // Unset defaults must stay absent from persistent domain after init.
        let defaultManager = ThermalManager(
            sensorClient: .mock {
                _ = await counter.increment()
                return .idle
            },
            userDefaults: userDefaults,
            startsPolling: true
        )
        let persistentDomain = userDefaults.persistentDomain(forName: suiteName) ?? [:]
        #expect(!defaultManager.showSystemStatsInMenuBar)
        #expect(persistentDomain[ThermalManager.DefaultsKey.showSystemStatsInMenuBar] == nil)
        #expect(persistentDomain[ThermalManager.DefaultsKey.showUsagePercentages] == nil)
        #expect(persistentDomain[ThermalManager.DefaultsKey.showTemperatures] == nil)

        // Pre-enabled defaults with `startsPolling: false` must NOT fire `didSet` polling during init.
        userDefaults.set(true, forKey: ThermalManager.DefaultsKey.showSystemStatsInMenuBar)
        let previewManager = ThermalManager(
            sensorClient: .mock {
                _ = await counter.increment()
                return .idle
            },
            userDefaults: userDefaults,
            startsPolling: false
        )
        #expect(previewManager.showSystemStatsInMenuBar)
        try await Task.sleep(for: .milliseconds(30))
        #expect(await counter.value == 0)
    }

    @Test @MainActor func thermalManagerPersistsSystemMonitorSettings() {
        let userDefaults = makeIsolatedUserDefaults()
        let manager = ThermalManager(
            sensorClient: .mock { .idle },
            userDefaults: userDefaults,
            startsPolling: false
        )

        manager.showSystemStatsInMenuBar = true
        manager.showUsagePercentages = false
        manager.showTemperatures = true

        let restoredManager = ThermalManager(
            sensorClient: .mock { .idle },
            userDefaults: userDefaults,
            startsPolling: false
        )

        #expect(userDefaults.bool(forKey: ThermalManager.DefaultsKey.showSystemStatsInMenuBar))
        #expect(restoredManager.showSystemStatsInMenuBar)
        #expect(!restoredManager.showUsagePercentages)
        #expect(restoredManager.showTemperatures)
    }

    /// The kernel's `SMCParamStruct` is 80 bytes. Swift gives no C layout guarantee and will
    /// happily pack `SMCKeyInfo`'s tail padding, which shifts every later field 4 bytes low
    /// and makes every SMC call fail. Pin the layout so that can never regress silently.
    @Test func smcParamStructMatchesKernelLayout() {
        #expect(MemoryLayout<SMCParamStruct>.stride == SMCParamStruct.kernelSize)
        #expect(MemoryLayout<SMCKeyInfo>.size == 12)
        #expect(MemoryLayout<SMCParamStruct>.offset(of: \.keyInfo) == 28)
        #expect(MemoryLayout<SMCParamStruct>.offset(of: \.result) == 40)
        #expect(MemoryLayout<SMCParamStruct>.offset(of: \.data32) == 44)
        #expect(MemoryLayout<SMCParamStruct>.offset(of: \.bytes) == 48)
    }

    @Test func smcDecoderRoundTripsKeysAndTypeCodes() {
        #expect(SMCDecoder.key("TC0P") == 0x5443_3050)
        #expect(SMCDecoder.name(0x5443_3050) == "TC0P")
        #expect(SMCDecoder.name(SMCDecoder.key("#KEY")) == "#KEY")
        #expect(SMCDecoder.name(SMCDecoder.key("flt ")) == "flt ")
    }

    /// Bytes captured from a real `Tp09` sensor. The SMC returns `flt ` payloads little-endian;
    /// decoding them big-endian yields -2.19e-12 rather than a temperature.
    @Test func smcDecoderDecodesFloatPayloadsLittleEndian() {
        let decoded = SMCDecoder.temperature(
            bytes: [0xac, 0x1a, 0x5a, 0x42],
            dataSize: 4,
            dataType: SMCDecoder.key("flt ")
        )

        #expect(decoded != nil)
        #expect(abs((decoded ?? 0) - 54.53) < 0.01)
    }

    /// `sp78` is signed 8.8 fixed point. Assembling it as `Int16(bytes[0]) << 8` traps on
    /// overflow for anything at or above 128C and loses the sign bit for sub-zero readings.
    @Test func smcDecoderDecodesSignedFixedPointWithoutOverflow() {
        let type = SMCDecoder.key("sp78")

        #expect(SMCDecoder.temperature(bytes: [0x32, 0x80], dataSize: 2, dataType: type) == 50.5)
        #expect(SMCDecoder.temperature(bytes: [0x80, 0x00], dataSize: 2, dataType: type) == -128.0)
        #expect(SMCDecoder.temperature(bytes: [0xff, 0x00], dataSize: 2, dataType: type) == -1.0)
        #expect(SMCDecoder.temperature(bytes: [0x7f, 0x00], dataSize: 2, dataType: type) == 127.0)
    }

    @Test func smcDecoderDecodesUnsignedFixedPoint() {
        #expect(SMCDecoder.temperature(
            bytes: [0x00, 0xc8],
            dataSize: 2,
            dataType: SMCDecoder.key("fpe2")
        ) == 50.0)
    }

    @Test func smcDecoderRejectsUnknownTypesAndTruncatedPayloads() {
        #expect(SMCDecoder.temperature(bytes: [0x01, 0x02, 0x03, 0x04], dataSize: 4, dataType: SMCDecoder.key("ui32")) == nil)
        #expect(SMCDecoder.temperature(bytes: [0x01, 0x02], dataSize: 2, dataType: SMCDecoder.key("flt ")) == nil)
        #expect(SMCDecoder.temperature(bytes: [0x01], dataSize: 1, dataType: SMCDecoder.key("sp78")) == nil)
        #expect(SMCDecoder.temperature(bytes: [], dataSize: 2, dataType: SMCDecoder.key("fpe2")) == nil)
    }

    /// Apple silicon spreads temperature across lowercase `Tp…`/`Tg…` cluster sensors; Intel
    /// uses a fixed set of uppercase keys. Neither family may swallow the other.
    @Test func smcDecoderClassifiesAppleSiliconAndIntelSensorKeys() {
        #expect(SMCDecoder.sensorRole(forKey: "Tp09") == .cpu)
        #expect(SMCDecoder.sensorRole(forKey: "Tp0U") == .cpu)
        #expect(SMCDecoder.sensorRole(forKey: "Tg0f") == .gpu)
        #expect(SMCDecoder.sensorRole(forKey: "TC0P") == .cpu)
        #expect(SMCDecoder.sensorRole(forKey: "TCXC") == .cpu)
        #expect(SMCDecoder.sensorRole(forKey: "TG0P") == .gpu)
        #expect(SMCDecoder.sensorRole(forKey: "TG0D") == .gpu)
        #expect(SMCDecoder.sensorRole(forKey: "TB0T") == nil)
        #expect(SMCDecoder.sensorRole(forKey: "#KEY") == nil)
        #expect(SMCDecoder.sensorRole(forKey: "TA0P") == nil)
    }

    @Test func smcDecoderFiltersImplausibleTemperatures() {
        #expect(SMCDecoder.isPlausibleTemperature(54.5))
        #expect(!SMCDecoder.isPlausibleTemperature(0))
        #expect(!SMCDecoder.isPlausibleTemperature(-40))
        #expect(!SMCDecoder.isPlausibleTemperature(3000))
    }

    @Test func smcDecoderAveragesClusterSamples() {
        #expect(SMCDecoder.average([]) == nil)
        #expect(SMCDecoder.average([50, 60, 70]) == 60)

        let reading = SMCDecoder.reading(
            cpuSamples: [50, 60],
            gpuSamples: [40],
            timestamp: Date(timeIntervalSince1970: 500)
        )

        #expect(reading.cpuCelsius == 55)
        #expect(reading.gpuCelsius == 40)
        #expect(reading.status == .available)
        #expect(reading.lastError == nil)
        #expect(reading.lastUpdated == Date(timeIntervalSince1970: 500))
    }

    @Test func smcDecoderReportsUnavailableWhenNoSamplesDecode() {
        let reading = SMCDecoder.reading(
            cpuSamples: [],
            gpuSamples: [],
            timestamp: Date(timeIntervalSince1970: 500)
        )

        #expect(reading.cpuCelsius == nil)
        #expect(reading.gpuCelsius == nil)
        #expect(reading.status == .unavailable)
        #expect(reading.lastError == "No CPU or GPU temperature sensors returned degree values.")
    }

    @Test func smcDecoderReportsPartialReadingWhenOnlyOneClusterResponds() {
        let reading = SMCDecoder.reading(cpuSamples: [61], gpuSamples: [])

        #expect(reading.cpuCelsius == 61)
        #expect(reading.gpuCelsius == nil)
        #expect(reading.status == .available)
    }

    @Test func smcSensorScannerWalksKeyTableAndKeepsTemperatureSensors() {
        let smc = FakeSMC(entries: [
            "Tp09": .float(54.0),
            "Tp0U": .float(58.0),
            "Tg0f": .float(46.0),
            "TB0T": .float(30.0),
            "Tp1t": .raw(type: "ui32", bytes: [0, 0, 0, 1]),
            "Tp1x": .float(-127.0)
        ])
        let scanner = SMCSensorScanner(transport: smc.transport())

        #expect(scanner.keyCount() == 6)

        let discovered = scanner.discoverSensors()
        let names = discovered.map { SMCDecoder.name($0.key) }.sorted()

        #expect(names == ["Tg0f", "Tp09", "Tp0U", "Tp1x"])
        #expect(discovered.filter { $0.role == .cpu }.count == 3)
        #expect(discovered.filter { $0.role == .gpu }.count == 1)
        #expect(scanner.reading(sensors: discovered).cpuCelsius == 56)
    }

    @Test func smcSensorCacheKeepsSensorsWithAnInvalidFirstSample() {
        let cache = SMCSensorCache()
        let initial = SMCSensorScanner(transport: FakeSMC(entries: [
            "Tp09": .float(-127.0),
            "Tg0f": .float(46.0)
        ]).transport())
        let recovered = SMCSensorScanner(transport: FakeSMC(entries: [
            "Tp09": .float(54.0),
            "Tg0f": .float(46.0)
        ]).transport())

        let first = initial.reading(sensors: cache.sensors(discover: initial.discoverSensors))
        #expect(first.cpuCelsius == nil)
        #expect(first.gpuCelsius == 46)

        let next = recovered.reading(sensors: cache.sensors(discover: recovered.discoverSensors))
        #expect(next.cpuCelsius == 54)
        #expect(next.gpuCelsius == 46)
    }

    @Test func smcSensorScannerAveragesDiscoveredClusters() {
        let smc = FakeSMC(entries: [
            "Tp09": .float(50.0),
            "Tp0U": .float(60.0),
            "Tg0f": .float(45.0),
            "Tg0k": .float(47.0)
        ])
        let scanner = SMCSensorScanner(transport: smc.transport())

        let reading = scanner.reading(
            sensors: scanner.discoverSensors(),
            timestamp: Date(timeIntervalSince1970: 900)
        )

        #expect(reading.cpuCelsius == 55)
        #expect(reading.gpuCelsius == 46)
        #expect(reading.status == .available)
        #expect(ThermalManager.menuBarTitle(for: reading, now: Date(timeIntervalSince1970: 900)) == "CPU 55°C  GPU 46°C")
    }

    @Test func smcSensorScannerHandlesUnresponsiveTransport() {
        let scanner = SMCSensorScanner(transport: SMCTransport { _ in nil })

        #expect(scanner.keyCount() == nil)
        #expect(scanner.key(at: 0) == nil)
        #expect(scanner.keyInfo(for: SMCDecoder.key("Tp09")) == nil)
        #expect(scanner.discoverSensors().isEmpty)

        let sensor = SMCSensor(
            key: SMCDecoder.key("Tp09"),
            role: .cpu,
            info: SMCKeyInfo(dataSize: 4, dataType: SMCDecoder.key("flt "))
        )
        #expect(scanner.temperature(for: sensor) == nil)
        #expect(scanner.reading(sensors: [sensor]).status == .unavailable)
    }

    @Test func thermalSensorErrorsDescribeThemselves() {
        #expect(ThermalSensorError.serviceUnavailable.errorDescription == "Temperature sensors are unavailable on this Mac.")
        #expect(ThermalSensorError.connectionFailed(-536_870_174).errorDescription
            == "Could not connect to temperature sensors. IOKit returned -536870174.")
        #expect(ThermalSensorError.unsupportedLayout.errorDescription
            == "Temperature sensors could not be read because the SMC request layout is unsupported.")
    }

    @Test func smcSensorCacheDiscoversOnceButRetriesAfterEmptySweep() {
        let cache = SMCSensorCache()
        let sensor = SMCSensor(
            key: SMCDecoder.key("Tp09"),
            role: .cpu,
            info: SMCKeyInfo(dataSize: 4, dataType: SMCDecoder.key("flt "))
        )

        var emptySweeps = 0
        #expect(cache.sensors { emptySweeps += 1; return [] }.isEmpty)
        #expect(cache.sensors { emptySweeps += 1; return [] }.isEmpty)
        // An empty sweep must not be cached, or a transient SMC failure would be permanent.
        #expect(emptySweeps == 2)

        var sweeps = 0
        #expect(cache.sensors { sweeps += 1; return [sensor] } == [sensor])
        #expect(cache.sensors { sweeps += 1; return [sensor] } == [sensor])
        #expect(sweeps == 1)
    }

    @Test func smcSensorScannerReturnsNoKeyCountWhenTableReadFailsOrCountIsImplausible() {
        // Key info for `#KEY` resolves, but the follow-up byte read does not.
        let scanner = SMCSensorScanner(transport: SMCTransport { input in
            guard input.data8 == 9 else { return nil }
            var output = SMCParamStruct()
            output.keyInfo = SMCKeyInfo(dataSize: 4, dataType: SMCDecoder.key("ui32"))
            return output
        })

        #expect(scanner.keyCount() == nil)
        #expect(scanner.discoverSensors().isEmpty)

        // Absurd `#KEY` counts must be rejected instead of spinning for billions of iterations.
        let oversized = SMCSensorScanner(transport: SMCTransport { input in
            var output = SMCParamStruct()
            switch input.data8 {
            case 9:
                output.keyInfo = SMCKeyInfo(dataSize: 4, dataType: SMCDecoder.key("ui32"))
                return output
            case 5:
                output.setBytesForTests([0xff, 0xff, 0xff, 0xff])
                return output
            default:
                return nil
            }
        })
        #expect(oversized.keyCount() == nil)
    }

    /// `.live` talks to real hardware, which a CI VM may not expose for SMC/GPU. Usage stats
    /// from Mach should always be plausible, and temperatures (when present) must stay in range.
    @Test func liveThermalSensorClientReadsOrReportsUnavailable() async {
        do {
            let reading = try await ThermalSensorClient.live.read()

            switch reading.status {
            case .available:
                #expect(reading.hasAnyMetric)
                for value in [reading.cpuUsagePercent, reading.gpuUsagePercent, reading.memoryUsagePercent].compactMap({ $0 }) {
                    #expect(value >= 0 && value <= 100)
                }
                for value in [reading.cpuCelsius, reading.gpuCelsius].compactMap({ $0 }) {
                    #expect(SMCDecoder.isPlausibleTemperature(value))
                }
            case .unavailable:
                #expect(!reading.hasAnyMetric)
                #expect(reading.lastError != nil)
            case .idle, .failed:
                Issue.record("live read returned an unexpected status: \(reading.status)")
            }
        } catch let error as ThermalSensorError {
            #expect(error.errorDescription != nil)
        } catch {
            Issue.record("live read threw an unexpected error: \(error)")
        }
    }

    @MainActor
    @Test func thermalManagerDescribesEachReadingState() {
        let manager = ThermalManager(
            sensorClient: .mock { .idle },
            userDefaults: makeIsolatedUserDefaults(),
            startsPolling: false
        )

        #expect(manager.statusDescription == "System monitor display disabled")
        #expect(manager.lastUpdatedDescription == "Never")
        #expect(manager.cpuDetailDescription == "CPU --")
        #expect(manager.gpuDetailDescription == "GPU --")
        #expect(manager.memoryDetailDescription == "Memory --")

        manager.showSystemStatsInMenuBar = true
        #expect(manager.statusDescription == "Waiting for system metrics")
        #expect(manager.menuBarTitle == "Stats --")
    }

    @MainActor
    @Test func thermalManagerReportsAvailableStaleAndUnavailableStates() async {
        let fresh = ThermalManager(
            sensorClient: .mock {
                ThermalReading(
                    cpuUsagePercent: 21,
                    gpuUsagePercent: 11,
                    memoryUsagePercent: 60,
                    memoryUsedBytes: 12_884_901_888,
                    memoryTotalBytes: 21_474_836_480,
                    cpuCelsius: 61,
                    gpuCelsius: 55,
                    lastUpdated: Date(),
                    status: .available,
                    lastError: nil
                )
            },
            userDefaults: makeIsolatedUserDefaults(),
            startsPolling: false
        )
        fresh.showSystemStatsInMenuBar = true
        await fresh.refresh()

        #expect(fresh.statusDescription == "System metrics available")
        #expect(fresh.menuBarTitle == "CPU 21% 61°C  GPU 11% 55°C  MEM 60%")
        #expect(fresh.cpuDetailDescription == "CPU 21% · 61°C")
        #expect(fresh.gpuDetailDescription == "GPU 11% · 55°C")
        #expect(fresh.memoryDetailDescription == "Memory 60% (12.0 GB / 20.0 GB)")
        #expect(fresh.lastUpdatedDescription != "Never")

        let stale = ThermalManager(
            sensorClient: .mock {
                ThermalReading(
                    cpuUsagePercent: 21,
                    cpuCelsius: 61,
                    gpuCelsius: 55,
                    lastUpdated: Date().addingTimeInterval(-ThermalManager.staleInterval - 10),
                    status: .available,
                    lastError: nil
                )
            },
            userDefaults: makeIsolatedUserDefaults(),
            startsPolling: false
        )
        stale.showSystemStatsInMenuBar = true
        await stale.refresh()
        #expect(stale.statusDescription == "System metrics stale")

        let unavailable = ThermalManager(
            sensorClient: .mock { SMCDecoder.reading(cpuSamples: [], gpuSamples: []) },
            userDefaults: makeIsolatedUserDefaults(),
            startsPolling: false
        )
        unavailable.showSystemStatsInMenuBar = true
        await unavailable.refresh()
        #expect(unavailable.statusDescription == "System metrics unavailable")
        #expect(unavailable.cpuDetailDescription == "CPU unavailable")
    }

    @MainActor
    @Test func disablingThermalDisplayDuringReadKeepsItIdle() async throws {
        let manager = ThermalManager(sensorClient: .mock {
            try await Task.sleep(for: .seconds(60))
            return .idle
        }, userDefaults: makeIsolatedUserDefaults())
        manager.showSystemStatsInMenuBar = true
        try await pollUntil { manager.isRefreshing }
        manager.showSystemStatsInMenuBar = false
        await Task.yield()
        #expect(manager.reading == .idle)
        #expect(!manager.isRefreshing)
    }

    @MainActor
    @Test func cancellingStandaloneRefreshResetsIsRefreshing() async throws {
        let manager = ThermalManager(
            sensorClient: .mock {
                try await Task.sleep(for: .seconds(60))
                return .idle
            },
            userDefaults: makeIsolatedUserDefaults(),
            startsPolling: false
        )

        let task = Task {
            await manager.refresh()
        }
        try await pollUntil { manager.isRefreshing }
        task.cancel()
        await task.value
        #expect(!manager.isRefreshing)
    }

    /// Enabling the toggle must start a repeating poll, and disabling it must stop it and
    /// reset the reading rather than leave stale metrics on screen.
    @MainActor
    @Test func thermalManagerPollsRepeatedlyWhileEnabled() async throws {
        let counter = RefreshCounter()
        let manager = ThermalManager(
            sensorClient: .mock {
                let count = await counter.increment()
                return ThermalReading(
                    cpuUsagePercent: Double(10 + count),
                    memoryUsagePercent: 50,
                    cpuCelsius: Double(60 + count),
                    gpuCelsius: nil,
                    lastUpdated: Date(),
                    status: .available,
                    lastError: nil
                )
            },
            userDefaults: makeIsolatedUserDefaults(),
            startsPolling: true,
            pollingInterval: .milliseconds(20)
        )

        manager.showSystemStatsInMenuBar = true

        try await pollUntil { await counter.value >= 3 }
        #expect(manager.reading.cpuUsagePercent != nil)
        #expect(manager.reading.cpuCelsius != nil)

        manager.showSystemStatsInMenuBar = false
        #expect(manager.reading == .idle)

        let afterCancel = await counter.value
        try await Task.sleep(for: .milliseconds(120))
        #expect(await counter.value <= afterCancel + 1)
    }

    @MainActor
    @Test func thermalSettingsViewRendersReadingAndErrorStates() async {
        let available = ThermalManager(
            sensorClient: .mock {
                ThermalReading(
                    cpuUsagePercent: 22,
                    gpuUsagePercent: 14,
                    memoryUsagePercent: 58,
                    memoryUsedBytes: 13_958_643_712,
                    memoryTotalBytes: 25_769_803_776,
                    cpuCelsius: 61,
                    gpuCelsius: 55,
                    lastUpdated: Date(),
                    status: .available,
                    lastError: nil
                )
            },
            userDefaults: makeIsolatedUserDefaults(),
            startsPolling: false
        )
        available.showSystemStatsInMenuBar = true
        await available.refresh()
        renderForTests(ThermalSettingsView().environment(available))

        let failing = ThermalManager(
            sensorClient: .mock { throw ThermalSensorError.serviceUnavailable },
            userDefaults: makeIsolatedUserDefaults(),
            startsPolling: false
        )
        failing.showSystemStatsInMenuBar = true
        // Refresh first so `reading.lastError` is populated and the warning row actually renders.
        await failing.refresh()
        #expect(failing.reading.lastError != nil)
        renderForTests(ThermalSettingsView().environment(failing))
    }

    @MainActor
    @Test func menuBarAndSettingsRootRenderWithThermalSection() async {
        let accessibilityManager = AccessibilityManager()
        let thermalManager = ThermalManager(
            sensorClient: .mock {
                ThermalReading(
                    cpuUsagePercent: 19,
                    gpuUsagePercent: 9,
                    memoryUsagePercent: 62,
                    cpuCelsius: 58,
                    gpuCelsius: 49,
                    lastUpdated: Date(),
                    status: .available,
                    lastError: nil
                )
            },
            userDefaults: makeIsolatedUserDefaults(),
            startsPolling: false
        )

        renderForTests(
            MenuBarManager()
                .environment(accessibilityManager)
                .environment(KeyboardManager(accessibilityManager: accessibilityManager))
                .environment(MouseManager(accessibilityManager: accessibilityManager))
                .environment(thermalManager)
                .environment(LaunchAtLogin())
        )

        thermalManager.showSystemStatsInMenuBar = true
        await thermalManager.refresh()
        renderForTests(
            MenuBarManager()
                .environment(accessibilityManager)
                .environment(KeyboardManager(accessibilityManager: accessibilityManager))
                .environment(MouseManager(accessibilityManager: accessibilityManager))
                .environment(thermalManager)
                .environment(LaunchAtLogin())
        )

        let failingManager = ThermalManager(
            sensorClient: .mock { throw ThermalSensorError.serviceUnavailable },
            userDefaults: makeIsolatedUserDefaults(),
            startsPolling: false
        )
        failingManager.showSystemStatsInMenuBar = true
        await failingManager.refresh()
        renderForTests(
            MenuBarManager()
                .environment(accessibilityManager)
                .environment(KeyboardManager(accessibilityManager: accessibilityManager))
                .environment(MouseManager(accessibilityManager: accessibilityManager))
                .environment(failingManager)
                .environment(LaunchAtLogin())
        )

        renderForTests(
            SettingsRootView()
                .environment(accessibilityManager)
                .environment(KeyboardManager(accessibilityManager: accessibilityManager))
                .environment(MouseManager(accessibilityManager: accessibilityManager))
                .environment(thermalManager)
                .environment(LaunchAtLogin())
                .environment(CleanupManager())
        )
    }
    @Test func tapDisabledEventTypesAreRecognized() {
        #expect(CGEventType.tapDisabledByTimeout.isTapDisabledEvent)
        #expect(CGEventType.tapDisabledByUserInput.isTapDisabledEvent)
        #expect(!CGEventType.scrollWheel.isTapDisabledEvent)
        #expect(!CGEventType.otherMouseDown.isTapDisabledEvent)
        #expect(!CGEventType.keyDown.isTapDisabledEvent)
    }

    @Test func eventTapCallbacksDoNotRetainPassThroughEvents() throws {
        let callbacks: [(CGEventTapCallBack, CGEventType)] = [
            (scrollEventCallback, .scrollWheel),
            (buttonEventCallback, .otherMouseDown),
            (keyboardEventCallback, .keyDown)
        ]

        for (callback, type) in callbacks {
            let event = try #require(CGEvent(source: nil))
            let retainCountBeforeCallback = CFGetRetainCount(event)
            let result = try invokeRawTapCallback(callback, type: type, event: event)

            #expect(result?.toOpaque() == Unmanaged.passUnretained(event).toOpaque())
            #expect(CFGetRetainCount(event) == retainCountBeforeCallback)
        }
    }

    @Test func mouseEventCallbacksPassThroughTapDisabledNotifications() throws {
        let suiteName = "MouseTapDisabledTests-\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let manager = makeMouseManager(userDefaults: userDefaults)
        let scrollEvent = try #require(CGEvent(source: nil))
        let buttonEvent = try #require(CGEvent(source: nil))

        let scrollResult = try invokeTapCallback(
            scrollEventCallback,
            refconObject: manager,
            type: .tapDisabledByTimeout,
            event: scrollEvent
        )
        let buttonResult = try invokeTapCallback(
            buttonEventCallback,
            refconObject: manager,
            type: .tapDisabledByUserInput,
            event: buttonEvent
        )

        #expect(scrollResult === scrollEvent)
        #expect(buttonResult === buttonEvent)
    }

    @Test func keyboardEventCallbackPassesThroughTimeoutNotificationsWhileBlocking() throws {
        let suiteName = "KeyboardTapDisabledTests-\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let manager = makeKeyboardManager(userDefaults: userDefaults)
        manager.keyboardBlocked = true

        let disabledNotification = try #require(CGEvent(source: nil))
        let notificationResult = try invokeTapCallback(
            keyboardEventCallback,
            refconObject: manager,
            type: .tapDisabledByTimeout,
            event: disabledNotification
        )
        #expect(notificationResult === disabledNotification)

        // A stall is not a user request: the block stays on.
        #expect(manager.keyboardBlocked)

        let keyDownEvent = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true))
        let keyDownResult = try invokeTapCallback(
            keyboardEventCallback,
            refconObject: manager,
            type: .keyDown,
            event: keyDownEvent
        )
        #expect(keyDownResult == nil)
    }

    @Test func keyboardTapDisabledByUserInputReleasesKeyboardBlock() async throws {
        let suiteName = "KeyboardUserInputDisableTests-\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let manager = makeKeyboardManager(userDefaults: userDefaults)
        manager.keyboardBlocked = true

        let notification = try #require(CGEvent(source: nil))
        let result = try invokeTapCallback(
            keyboardEventCallback,
            refconObject: manager,
            type: .tapDisabledByUserInput,
            event: notification
        )
        #expect(result === notification)

        // The release is hopped off the tap callback, so drain the main queue.
        await MainActor.run {}

        // The OS-level escape from Block Keyboard must actually unblock it,
        // otherwise the toggle claims to be blocking a keyboard that works.
        #expect(!manager.keyboardBlocked)

        let keyDownEvent = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true))
        let keyDownResult = try invokeTapCallback(
            keyboardEventCallback,
            refconObject: manager,
            type: .keyDown,
            event: keyDownEvent
        )
        #expect(keyDownResult === keyDownEvent)
    }

    @Test func keyboardTapDisabledByUserInputWithoutBlockingKeepsDebounceAlive() throws {
        let suiteName = "KeyboardUserInputDebounceTests-\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let manager = makeKeyboardManager(userDefaults: userDefaults)
        manager.keyboardDebounceEnabled = true

        let notification = try #require(CGEvent(source: nil))
        let result = try invokeTapCallback(
            keyboardEventCallback,
            refconObject: manager,
            type: .tapDisabledByUserInput,
            event: notification
        )

        // Debounce is not a lockout, so there is no escape to honour here.
        #expect(result === notification)
        #expect(!manager.keyboardBlocked)
        #expect(manager.keyboardDebounceEnabled)
    }

    @Test func mouseButtonActionRoundTripsRemainingCases() throws {
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()

        for action in MouseButtonAction.allCases {
            let data = try encoder.encode(action)
            let decoded = try decoder.decode(MouseButtonAction.self, from: data)
            #expect(decoded == action)
        }
    }

    // `object(forKey:)` also reports registration-domain values, so it cannot tell
    // a registered fallback apart from a stored one. `persistentDomain(forName:)`
    // sees only what was actually written, which is what these tests care about.
    @Test func mouseManagerInitDoesNotPersistRegisteredDefaults() throws {
        let suiteName = "MouseManagerRegisteredDefaultsTests-\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let manager = makeMouseManager(userDefaults: userDefaults)
        let persistentDomain = userDefaults.persistentDomain(forName: suiteName) ?? [:]

        #expect(persistentDomain[MouseManager.DefaultsKey.mouseButtonsEnabled] == nil)
        #expect(persistentDomain[MouseManager.DefaultsKey.naturalScrollEnabled] == nil)
        #expect(persistentDomain[MouseManager.DefaultsKey.citrixPassthroughEnabled] == nil)

        #expect(userDefaults.bool(forKey: MouseManager.DefaultsKey.mouseButtonsEnabled))
        #expect(userDefaults.bool(forKey: MouseManager.DefaultsKey.naturalScrollEnabled))
        #expect(userDefaults.bool(forKey: MouseManager.DefaultsKey.citrixPassthroughEnabled))

        #expect(manager.mouseButtonsEnabled)
        #expect(manager.naturalScrollEnabled)
        #expect(manager.citrixPassthroughEnabled)
    }

    @Test func keyboardManagerInitDoesNotPersistRegisteredDefaults() throws {
        let suiteName = "KeyboardManagerRegisteredDefaultsTests-\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let manager = makeKeyboardManager(userDefaults: userDefaults)
        let persistentDomain = userDefaults.persistentDomain(forName: suiteName) ?? [:]

        #expect(persistentDomain[KeyboardManager.DefaultsKey.keyboardDebounceEnabled] == nil)
        #expect(persistentDomain[KeyboardManager.DefaultsKey.keyboardDebounceDelayMilliseconds] == nil)

        #expect(!userDefaults.bool(forKey: KeyboardManager.DefaultsKey.keyboardDebounceEnabled))
        #expect(
            userDefaults.double(forKey: KeyboardManager.DefaultsKey.keyboardDebounceDelayMilliseconds)
                == KeyboardManager.Defaults.keyboardDebounceDelayMilliseconds
        )

        #expect(!manager.keyboardDebounceEnabled)
        #expect(manager.keyboardDebounceDelayMilliseconds == KeyboardManager.Defaults.keyboardDebounceDelayMilliseconds)
    }

    @Test func keyboardManagerClampsPersistedDebounceWindowOnLoad() throws {
        let suiteName = "KeyboardManagerPersistedClampTests-\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        userDefaults.set(500, forKey: KeyboardManager.DefaultsKey.keyboardDebounceDelayMilliseconds)
        #expect(makeKeyboardManager(userDefaults: userDefaults).keyboardDebounceDelayMilliseconds == 100)

        userDefaults.set(1, forKey: KeyboardManager.DefaultsKey.keyboardDebounceDelayMilliseconds)
        #expect(makeKeyboardManager(userDefaults: userDefaults).keyboardDebounceDelayMilliseconds == 5)
    }

    @Test func launchAtLoginRefreshReflectsRegistrationState() {
        let registration = LaunchAtLoginRegistrationStub()
        let launchAtLogin = LaunchAtLogin(
            notificationCenter: NotificationCenter(),
            isRegistered: { registration.isRegistered }
        )

        #expect(!launchAtLogin.isEnabled)

        registration.isRegistered = true
        launchAtLogin.refresh()
        #expect(launchAtLogin.isEnabled)

        registration.isRegistered = false
        launchAtLogin.refresh()
        #expect(!launchAtLogin.isEnabled)
    }

    @MainActor
    @Test func launchAtLoginRefreshesWhenAppBecomesActive() async {
        let center = NotificationCenter()
        let registration = LaunchAtLoginRegistrationStub()
        let launchAtLogin = LaunchAtLogin(
            notificationCenter: center,
            isRegistered: { registration.isRegistered }
        )

        #expect(!launchAtLogin.isEnabled)

        registration.isRegistered = true
        center.post(name: NSApplication.didBecomeActiveNotification, object: nil)

        for _ in 0..<200 where !launchAtLogin.isEnabled {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }

        #expect(launchAtLogin.isEnabled)
    }

    @Test func cleanupScanCountsHiddenFilesTowardDirectoryTotals() throws {
        let fileManager = FileManager.default
        let rootURL = fileManager.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let cacheDirectoryURL = rootURL.appending(path: "HiddenFixture", directoryHint: .isDirectory)
        let hiddenDirectoryURL = cacheDirectoryURL.appending(path: ".hidden-subdir", directoryHint: .isDirectory)
        let hiddenFileURL = cacheDirectoryURL.appending(path: ".hidden-cache.bin")
        let hiddenNestedFileURL = hiddenDirectoryURL.appending(path: "nested.bin")
        let hiddenPayload = Data(repeating: 0xCD, count: 64 * 1024)
        let nestedPayload = Data(repeating: 0xCE, count: 32 * 1024)

        try fileManager.createDirectory(at: hiddenDirectoryURL, withIntermediateDirectories: true)
        try hiddenPayload.write(to: hiddenFileURL)
        try nestedPayload.write(to: hiddenNestedFileURL)
        defer {
            try? fileManager.removeItem(at: rootURL)
        }

        let category = CleanupCategory(
            id: .userCaches,
            title: "Test Caches",
            subtitle: "Fixture category",
            systemImage: "internaldrive",
            paths: [rootURL],
            riskLevel: .safe
        )

        let result = try CleanupManager.scan(category: category)

        #expect(result.itemCount == 1)
        #expect(result.items.first?.url.resolvingSymlinksInPath() == cacheDirectoryURL.resolvingSymlinksInPath())
        #expect(result.items.first?.isDirectory == true)
        #expect(result.items.first?.modifiedDate != nil)
        // Hidden entries are the directory's only content, so the total is proof
        // both the dotfile and the dot-directory's contents were walked.
        #expect(result.totalBytes >= Int64(hiddenPayload.count + nestedPayload.count))
    }

    @Test @MainActor func cleanupManagerConcurrentScanKeepsDeclaredCategoryOrder() async throws {
        let fileManager = FileManager.default
        let rootURL = fileManager.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer {
            try? fileManager.removeItem(at: rootURL)
        }

        // Deliberately not `CleanupCategoryID.allCases` order, so the assertion
        // below can only pass if results follow the declared category order.
        let orderedIDs: [CleanupCategoryID] = [.xcodeDerivedData, .trash, .logs, .userCaches, .temporaryFiles]
        var categories: [CleanupCategory] = []

        for (offset, id) in orderedIDs.enumerated() {
            let categoryRootURL = rootURL.appending(path: id.rawValue, directoryHint: .isDirectory)
            let candidateURL = categoryRootURL.appending(path: "candidate", directoryHint: .isDirectory)
            // The first category gets a far deeper tree, so under concurrent
            // scanning it is very unlikely to be the first one to finish.
            let nestedCount = offset == 0 ? 120 : 1

            for index in 0..<nestedCount {
                let nestedURL = candidateURL.appending(path: "nested-\(index)", directoryHint: .isDirectory)
                try fileManager.createDirectory(at: nestedURL, withIntermediateDirectories: true)
                try Data(repeating: 0xEF, count: 4 * 1024)
                    .write(to: nestedURL.appending(path: "payload-\(index).bin"))
            }

            categories.append(
                CleanupCategory(
                    id: id,
                    title: id.rawValue,
                    subtitle: "Fixture category",
                    systemImage: "trash",
                    paths: [categoryRootURL],
                    riskLevel: .safe
                )
            )
        }

        let manager = CleanupManager(categories: categories)

        await manager.scan()

        #expect(manager.lastError == nil)
        #expect(!manager.isScanning)
        #expect(manager.lastScanDate != nil)
        #expect(manager.scanResults.map(\.category.id) == orderedIDs)
        #expect(manager.scanResults.allSatisfy { $0.itemCount == 1 })
        #expect(manager.totalReclaimableBytes > 0)

        let deepestTotalBytes = try #require(manager.scanResults.first?.totalBytes)
        let shallowTotalBytes = try #require(manager.scanResults.last?.totalBytes)
        #expect(deepestTotalBytes > shallowTotalBytes)
    }
}

private final class LaunchAtLoginRegistrationStub {
    var isRegistered = false
}

private actor RefreshCounter {
    private(set) var value = 0

    func increment() -> Int {
        value += 1
        return value
    }
}

/// Waits for an asynchronous condition instead of sleeping a fixed amount, so the polling
/// tests stay fast locally without becoming flaky on a loaded CI runner.
private func pollUntil(
    timeout: Duration = .seconds(5),
    _ condition: () async -> Bool
) async throws {
    let deadline = ContinuousClock.now.advanced(by: timeout)

    while ContinuousClock.now < deadline {
        if await condition() {
            return
        }

        try await Task.sleep(for: .milliseconds(10))
    }

    Issue.record("condition was not met within \(timeout)")
}

/// Forces SwiftUI to evaluate a view's `body` so view code counts as executed.
@MainActor
private func renderForTests(_ view: some View) {
    let hostingView = NSHostingView(rootView: view)
    hostingView.frame = CGRect(x: 0, y: 0, width: 600, height: 700)
    hostingView.layoutSubtreeIfNeeded()
}

/// An in-memory stand-in for the AppleSMC key table, driving `SMCSensorScanner` without IOKit.
private struct FakeSMC {
    enum Entry {
        case float(Float)
        case raw(type: String, bytes: [UInt8])

        var type: String {
            switch self {
            case .float: return "flt "
            case .raw(let type, _): return type
            }
        }

        var bytes: [UInt8] {
            switch self {
            case .float(let value):
                let bits = value.bitPattern
                // The SMC reports `flt ` payloads little-endian.
                return [
                    UInt8(bits & 0xff),
                    UInt8((bits >> 8) & 0xff),
                    UInt8((bits >> 16) & 0xff),
                    UInt8((bits >> 24) & 0xff)
                ]
            case .raw(_, let bytes):
                return bytes
            }
        }
    }

    let entries: [String: Entry]
    let order: [String]

    init(entries: [String: Entry]) {
        self.entries = entries
        self.order = entries.keys.sorted()
    }

    func transport() -> SMCTransport {
        let entries = entries
        let order = order

        return SMCTransport { input in
            var output = SMCParamStruct()
            let name = SMCDecoder.name(input.key)

            switch input.data8 {
            case 8: // kSMCGetKeyFromIndex
                let index = Int(input.data32)
                guard index < order.count else { return nil }
                output.key = SMCDecoder.key(order[index])
                return output

            case 9: // kSMCGetKeyInfo
                if name == "#KEY" {
                    output.keyInfo = SMCKeyInfo(dataSize: 4, dataType: SMCDecoder.key("ui32"))
                    return output
                }
                guard let entry = entries[name] else { return nil }
                output.keyInfo = SMCKeyInfo(
                    dataSize: UInt32(entry.bytes.count),
                    dataType: SMCDecoder.key(entry.type)
                )
                return output

            case 5: // kSMCReadKey
                if name == "#KEY" {
                    let count = UInt32(order.count)
                    output.setBytesForTests([
                        UInt8((count >> 24) & 0xff),
                        UInt8((count >> 16) & 0xff),
                        UInt8((count >> 8) & 0xff),
                        UInt8(count & 0xff)
                    ])
                    return output
                }
                guard let entry = entries[name] else { return nil }
                output.setBytesForTests(entry.bytes)
                return output

            default:
                return nil
            }
        }
    }
}

private actor RefreshFlag {
    var shouldThrow = false

    func setShouldThrow(_ value: Bool) {
        shouldThrow = value
    }
}

private nonisolated extension SMCParamStruct {
    mutating func setBytesForTests(_ values: [UInt8]) {
        withUnsafeMutableBytes(of: &bytes) { rawBuffer in
            for (index, value) in values.prefix(rawBuffer.count).enumerated() {
                rawBuffer[index] = value
            }
        }
    }
}

private func makeMouseDevice(
    id: String = "123-456-location-789",
    name: String = "Test Mouse",
    vendorID: Int = 123,
    productID: Int = 456,
    button4Enabled: Bool = true,
    button5Enabled: Bool = true,
    button4Action: MouseButtonAction = .forward,
    button5Action: MouseButtonAction = .back
) -> MouseDevice {
    MouseDevice(
        id: id,
        name: name,
        vendorID: vendorID,
        productID: productID,
        button4Enabled: button4Enabled,
        button5Enabled: button5Enabled,
        button4Action: button4Action,
        button5Action: button5Action
    )
}

private func makeScrollEventDescriptor(
    vertical: Double,
    horizontal: Double,
    pointVertical: Double = 0,
    pointHorizontal: Double = 0,
    scrollPhase: Int64 = 0,
    momentumPhase: Int64 = 0
) -> ScrollEventDescriptor {
    ScrollEventDescriptor(
        deltas: ScrollWheelDeltas(vertical: vertical, horizontal: horizontal),
        pointDeltas: ScrollWheelDeltas(vertical: pointVertical, horizontal: pointHorizontal),
        scrollPhase: scrollPhase,
        momentumPhase: momentumPhase
    )
}

private func makeScrollEvent(axis1: Double, axis2: Double) -> CGEvent? {
    guard let event = CGEvent(
        scrollWheelEvent2Source: nil,
        units: .line,
        wheelCount: 2,
        wheel1: 0,
        wheel2: 0,
        wheel3: 0
    ) else {
        return nil
    }

    event.setDoubleValueField(.scrollWheelEventDeltaAxis1, value: axis1)
    event.setDoubleValueField(.scrollWheelEventDeltaAxis2, value: axis2)
    return event
}

private func makeKeyboardEvent(
    keyDown: Bool,
    keyCode: CGKeyCode = 0,
    timestamp: CGEventTimestamp? = nil
) -> CGEvent? {
    guard let event = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: keyDown) else {
        return nil
    }

    if let timestamp {
        event.timestamp = timestamp
    }

    return event
}

private func makeMouseManager(userDefaults: UserDefaults) -> MouseManager {
    MouseManager(
        userDefaults: userDefaults,
        accessibilityManager: AccessibilityManager()
    )
}

private func makeKeyboardManager(userDefaults: UserDefaults) -> KeyboardManager {
    KeyboardManager(
        userDefaults: userDefaults,
        accessibilityManager: AccessibilityManager()
    )
}

private func makeIsolatedUserDefaults() -> UserDefaults {
    let suiteName = "macos-support-tools-tests-\(UUID().uuidString)"
    let userDefaults = UserDefaults(suiteName: suiteName)!
    userDefaults.removePersistentDomain(forName: suiteName)
    return userDefaults
}

private func invokeTapCallback(
    _ callback: (CGEventTapProxy, CGEventType, CGEvent, UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>?,
    refconObject: AnyObject,
    type: CGEventType,
    event: CGEvent
) throws -> CGEvent? {
    // #require rather than a nil-returning guard: the callbacks under test return
    // nil to mean "event suppressed", so a helper that also returns nil on setup
    // failure would let those assertions pass for the wrong reason.
    let proxy = try #require(OpaquePointer(bitPattern: 1))

    let refcon = UnsafeMutableRawPointer(Unmanaged.passUnretained(refconObject).toOpaque())
    return callback(proxy, type, event, refcon)?.takeUnretainedValue()
}

private func invokeRawTapCallback(
    _ callback: CGEventTapCallBack,
    type: CGEventType,
    event: CGEvent
) throws -> Unmanaged<CGEvent>? {
    let proxy = try #require(OpaquePointer(bitPattern: 1))
    return callback(proxy, type, event, nil)
}

private final class TrashRecorder: @unchecked Sendable {
    private(set) var urls: [URL] = []
    private let failingURLs: Set<URL>

    init(failingURLs: Set<URL> = []) {
        self.failingURLs = failingURLs
    }

    func record(_ url: URL) {
        urls.append(url)
    }

    func recordOrThrow(_ url: URL) throws {
        record(url)

        if failingURLs.contains(url) {
            throw TrashRecorderError(url: url)
        }
    }
}

private struct TrashRecorderError: LocalizedError {
    let url: URL

    var errorDescription: String? {
        "Trash failed for \(url.lastPathComponent)"
    }
}

private final class RecordingMouseTaps: MouseEventTapControlling {
    var isScrollTapInstalled = false
    var isButtonTapInstalled = false
    var installationFails = false
    func setupScrollEventTap() { isScrollTapInstalled = !installationFails }
    func setupButtonEventTap() { isButtonTapInstalled = !installationFails }
    func disableScrollEventTap() { isScrollTapInstalled = false }
    func disableButtonEventTap() { isButtonTapInstalled = false }
    func reenableScrollEventTap() {}
    func reenableButtonEventTap() {}
}

extension macos_support_toolsTests {
    @MainActor @Test func mouseTapsFollowDeviceSettingsAndPermissionLifecycle() {
        let suite = "ConditionalMouseTaps-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let access = AccessibilityManager()
        access.isAccessibilityEnabled = true
        let taps = RecordingMouseTaps()
        let manager = MouseManager(userDefaults: defaults, accessibilityManager: access, eventTapController: taps)
        let device = makeMouseDevice()
        manager.setDetectedDevices([device])
        manager.naturalScrollEnabled = false
        #expect(!taps.isScrollTapInstalled && !taps.isButtonTapInstalled)

        manager.startSystemServices()
        manager.setDetectedDevices([])
        #expect(!taps.isScrollTapInstalled && !taps.isButtonTapInstalled)
        #expect(manager.tapStatus == "Inactive - No mouse features in use")
        manager.addDevice(device)
        #expect(taps.isScrollTapInstalled && taps.isButtonTapInstalled)
        #expect(manager.tapStatus == "Active")
        manager.startSystemServices()
        #expect(taps.isScrollTapInstalled && taps.isButtonTapInstalled)

        manager.naturalScrollEnabled = true
        #expect(!taps.isScrollTapInstalled && taps.isButtonTapInstalled)
        #expect(manager.tapStatus == "Active")
        manager.mouseButtonsEnabled = false
        #expect(!taps.isScrollTapInstalled && !taps.isButtonTapInstalled)
        #expect(manager.tapStatus == "Inactive - No mouse features in use")
        manager.naturalScrollEnabled = false
        #expect(taps.isScrollTapInstalled && !taps.isButtonTapInstalled)
        #expect(manager.tapStatus == "Active")
        manager.mouseButtonsEnabled = true

        manager.updateButtonSettings(for: device.id, buttonType: .button4, enabled: false)
        manager.updateButtonSettings(for: device.id, buttonType: .button5, enabled: false)
        #expect(!taps.isButtonTapInstalled)
        manager.updateButtonSettings(for: device.id, buttonType: .button4, enabled: true)
        #expect(taps.isButtonTapInstalled)
        manager.updateButtonAction(for: device.id, buttonType: .button4, action: .none)
        #expect(!taps.isButtonTapInstalled)
        manager.updateButtonAction(for: device.id, buttonType: .button4, action: .forward)
        #expect(taps.isButtonTapInstalled)

        access.isAccessibilityEnabled = false
        #expect(!taps.isScrollTapInstalled && !taps.isButtonTapInstalled)
        #expect(manager.tapStatus == "Inactive - Accessibility permission required")
        access.isAccessibilityEnabled = true
        #expect(taps.isScrollTapInstalled && taps.isButtonTapInstalled)
        manager.removeDevice(withID: device.id)
        #expect(!taps.isScrollTapInstalled && !taps.isButtonTapInstalled)

        taps.installationFails = true
        manager.addDevice(device)
        #expect(manager.tapStatus == "Inactive - Event tap unavailable")
    }
}
