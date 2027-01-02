import Testing
@testable import DeviceService

private func mouse(_ level: Int) -> PeripheralReading { PeripheralReading(name: "Magic Mouse", level: level) }

@Test func aLowMouseIsToldAtTwentyAndAtTenAndAfterACharge() {
    var watch = LowBatteryWatch()
    #expect(watch.update([mouse(21)]) == nil)
    #expect(watch.update([mouse(20)]) == mouse(20))
    #expect(watch.update([mouse(17)]) == nil)
    #expect(watch.update([]) == nil, "gone for a while")
    #expect(watch.update([mouse(9)]) == mouse(9))
    #expect(watch.update([mouse(4)]) == nil)
    #expect(watch.update([mouse(15)]) == nil, "on the charger")
    #expect(watch.update([mouse(90)]) == nil)
    #expect(watch.update([mouse(8)]) == mouse(8), "straight past twenty")
    #expect(watch.update([mouse(7)]) == nil)
}

@Test func twoLowDevicesTakeTurnsLowestFirst() {
    var watch = LowBatteryWatch()
    let both = [PeripheralReading(name: "K", level: 18), PeripheralReading(name: "M", level: 6)]
    #expect(watch.update(both)?.name == "M")
    #expect(watch.update(both)?.name == "K")
    #expect(watch.update(both) == nil)
}

@Test func aDeviceBothListsKnowIsReadOnce() {
    let readings = PeripheralReading.merged(
        bluetooth: [
            BluetoothPeripheral(name: "Ana's Magic Mouse", minorType: "Mouse", levels: .init(main: 12), isConnected: true),
            BluetoothPeripheral(name: "Buds", minorType: "Headphones", levels: .init(left: 40, right: 15, case: 3), isConnected: true),
            BluetoothPeripheral(name: "Old", minorType: "Keyboard", levels: .init(main: 2), isConnected: false),
        ],
        hid: [.init(product: "Magic Mouse", levels: .init(main: 12)), .init(product: "Magic Keyboard", levels: .init(main: 50))])
    #expect(readings == [
        PeripheralReading(name: "Ana's Magic Mouse", level: 12, kind: "Mouse"),
        PeripheralReading(name: "Buds", level: 15, kind: "Headphones"),
        PeripheralReading(name: "Magic Keyboard", level: 50),
    ])
    #expect(readings[0].symbolName == "magicmouse.fill")
    #expect(PeripheralReading(name: "MX", level: 1, kind: "Mouse").symbolName == "magicmouse.fill")
}
