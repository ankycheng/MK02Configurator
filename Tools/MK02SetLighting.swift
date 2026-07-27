import Foundation

@main
struct MK02SetLighting {
    static func main() {
        guard CommandLine.arguments.count == 2,
              let rawMode = UInt8(CommandLine.arguments[1]),
              let mode = LightingMode(rawValue: rawMode)
        else {
            fputs("Usage: mk02-set-lighting MODE(0...14)\n", stderr)
            exit(64)
        }

        let device = MK02HIDDevice()
        var didWrite = false
        var finished = false
        var resultCode: Int32 = 1

        device.onConnectionChange = { connected, message in
            guard connected, !didWrite else {
                if !connected {
                    fputs("\(message)\n", stderr)
                }
                return
            }
            do {
                didWrite = true
                try device.sendRepeated(MK02Protocol.lightingPayload(mode: mode))
                device.requestConfiguration()
            } catch {
                fputs("\(error.localizedDescription)\n", stderr)
                resultCode = 2
                finished = true
            }
        }

        device.onReport = { report in
            guard !finished, didWrite, report.count >= 3,
                  report[0] == 2, report[1] == 8
            else {
                return
            }
            if report[2] == rawMode {
                print("Lighting mode verified: \(rawMode) (\(mode.name))")
                resultCode = 0
            } else {
                fputs("Verification failed: device returned mode \(report[2])\n", stderr)
                resultCode = 3
            }
            finished = true
        }

        device.start()
        let deadline = Date().addingTimeInterval(5)
        while !finished, Date() < deadline {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.05))
        }
        if !finished {
            fputs("Timed out waiting for MK-02BK.\n", stderr)
            resultCode = 4
        }
        device.stop()
        exit(resultCode)
    }
}
