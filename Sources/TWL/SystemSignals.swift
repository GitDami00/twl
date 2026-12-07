import AppKit
import CoreAudio
import CoreGraphics
import Foundation

final class SystemMonitor {
    private(set) var isScreenLocked: Bool = false
    private(set) var isSystemAsleep: Bool = false
    private(set) var isDisplayAsleep: Bool = false
    private var wasLockedOrAsleep: Bool = false

    var onLockOrSleep: (() -> Void)?
    var onUnlockOrWake: (() -> Void)?

    var isLockedOrAsleep: Bool {
        isScreenLocked || isSystemAsleep || isDisplayAsleep
    }

    init() {
        registerNotifications()
    }

    /// Seconds since last user input (keyboard, mouse, trackpad, scroll) via CoreGraphics.
    func currentIdleSeconds() -> TimeInterval {
        if let anyInputType = CGEventType(rawValue: UInt32.max) {
            let seconds = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInputType)
            if seconds.isFinite && seconds >= 0 {
                return seconds
            }
        }

        let trackedTypes: [CGEventType] = [
            .mouseMoved,
            .leftMouseDown,
            .rightMouseDown,
            .keyDown,
            .flagsChanged,
            .scrollWheel
        ]
        var minIdle = TimeInterval.greatestFiniteMagnitude
        for type in trackedTypes {
            let s = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: type)
            if s >= 0 && s < minIdle {
                minIdle = s
            }
        }
        return minIdle.isFinite ? minIdle : 0
    }

    /// Checks whether the default input device (or any dedicated input-only microphone)
    /// is actively running. Uses `kAudioDevicePropertyDeviceIsRunningSomewhere` and
    /// stream inspection so no microphone permission prompt is ever triggered, while
    /// avoiding false positives when output-only audio plays on a combined USB/headset device.
    func isDefaultMicrophoneInUse() -> Bool {
        let defaultInputID = defaultInputDeviceID()
        if defaultInputID != kAudioObjectUnknown {
            if isInputActive(on: defaultInputID, allowCombinedDevice: true) {
                return true
            }
        }

        // Also check any other dedicated input-only devices (e.g. webcam mic or AirPods input
        // selected directly inside Zoom/Meet while macOS default input is another mic).
        for deviceID in allAudioDeviceIDs() where deviceID != defaultInputID {
            if isInputActive(on: deviceID, allowCombinedDevice: false) {
                return true
            }
        }

        return false
    }

    private func defaultInputDeviceID() -> AudioDeviceID {
        var deviceID = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &deviceID
        )
        return status == noErr ? deviceID : AudioDeviceID(kAudioObjectUnknown)
    }

    private func allAudioDeviceIDs() -> [AudioDeviceID] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &dataSize
        ) == noErr, dataSize > 0 else {
            return []
        }

        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        guard count > 0 else { return [] }
        var devices = [AudioDeviceID](repeating: AudioDeviceID(kAudioObjectUnknown), count: count)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &dataSize,
            &devices
        ) == noErr else {
            return []
        }
        return devices
    }

    private func streamCount(for deviceID: AudioDeviceID, scope: AudioObjectPropertyScope) -> Int {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        let status = AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &dataSize)
        guard status == noErr else { return 0 }
        return Int(dataSize) / MemoryLayout<AudioStreamID>.size
    }

    private func isInputActive(on deviceID: AudioDeviceID, allowCombinedDevice: Bool) -> Bool {
        let inputStreams = streamCount(for: deviceID, scope: kAudioObjectPropertyScopeInput)
        guard inputStreams > 0 else { return false }

        let outputStreams = streamCount(for: deviceID, scope: kAudioObjectPropertyScopeOutput)
        if outputStreams > 0 && !allowCombinedDevice {
            return false
        }

        // First try querying `kAudioDevicePropertyDeviceIsRunningSomewhere` on the Input scope;
        // if the driver only answers on Global scope, fall back to Global scope only when
        // the device has no output streams (pure microphone) or when Input scope is unsupported.
        var isRunning: UInt32 = 0
        var runningSize = UInt32(MemoryLayout<UInt32>.size)
        var inputRunningAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
            mScope: kAudioObjectPropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )

        if AudioObjectHasProperty(deviceID, &inputRunningAddress),
           AudioObjectGetPropertyData(deviceID, &inputRunningAddress, 0, nil, &runningSize, &isRunning) == noErr {
            if isRunning != 0 {
                return true
            }
            if outputStreams > 0 {
                // Combined input+output device explicitly reported input scope is not running.
                return false
            }
        }

        // Pure input device (0 output streams) or driver that only exposes Global scope:
        guard outputStreams == 0 else { return false }

        var globalRunningAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        isRunning = 0
        runningSize = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(
            deviceID,
            &globalRunningAddress,
            0,
            nil,
            &runningSize,
            &isRunning
        ) == noErr else {
            return false
        }

        return isRunning != 0
    }

    private func registerNotifications() {
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(
            self,
            selector: #selector(screenDidLock),
            name: NSNotification.Name("com.apple.screenIsLocked"),
            object: nil
        )
        dnc.addObserver(
            self,
            selector: #selector(screenDidUnlock),
            name: NSNotification.Name("com.apple.screenIsUnlocked"),
            object: nil
        )

        let wsnc = NSWorkspace.shared.notificationCenter
        wsnc.addObserver(
            self,
            selector: #selector(systemWillSleep),
            name: NSWorkspace.willSleepNotification,
            object: nil
        )
        wsnc.addObserver(
            self,
            selector: #selector(systemDidWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
        wsnc.addObserver(
            self,
            selector: #selector(screensDidSleep),
            name: NSWorkspace.screensDidSleepNotification,
            object: nil
        )
        wsnc.addObserver(
            self,
            selector: #selector(screensDidWake),
            name: NSWorkspace.screensDidWakeNotification,
            object: nil
        )
    }

    private func notifyTransitionIfNeeded() {
        let current = isLockedOrAsleep
        guard current != wasLockedOrAsleep else { return }
        wasLockedOrAsleep = current
        if current {
            onLockOrSleep?()
        } else {
            onUnlockOrWake?()
        }
    }

    @objc private func screenDidLock(_ notification: Notification) {
        isScreenLocked = true
        notifyTransitionIfNeeded()
    }

    @objc private func screenDidUnlock(_ notification: Notification) {
        isScreenLocked = false
        notifyTransitionIfNeeded()
    }

    @objc private func systemWillSleep(_ notification: Notification) {
        isSystemAsleep = true
        notifyTransitionIfNeeded()
    }

    @objc private func systemDidWake(_ notification: Notification) {
        isSystemAsleep = false
        notifyTransitionIfNeeded()
    }

    @objc private func screensDidSleep(_ notification: Notification) {
        isDisplayAsleep = true
        notifyTransitionIfNeeded()
    }

    @objc private func screensDidWake(_ notification: Notification) {
        isDisplayAsleep = false
        notifyTransitionIfNeeded()
    }
}
