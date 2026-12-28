import DeviceActivity

/// Runs in the background: locks again when a pass ends, and every morning at 4.
final class Relocker: DeviceActivityMonitor {
    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        if activity == Shared.pass { Shields.endPass() }
    }
    override func eventDidReachThreshold(_ event: DeviceActivityEvent.Name, activity: DeviceActivityName) {
        super.eventDidReachThreshold(event, activity: activity)
        if event == Shared.firstUse { Checkin.firstPickup(Shared.load()) }
    }
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        if activity == Shared.daily { Shields.apply(Shared.load()) }
    }
}
