import Darwin
import Foundation

/// The helper's `running` mode (2027-01-02): started by the zsh block with each
/// command, it says nothing for ten seconds, then holds a line open to Ledge
/// for as long as the command runs. The block kills it when the command ends,
/// and it goes by itself when the shell does, so it never outlives either.
///
/// It sleeps in the kernel the whole time: no polling, for a command that may
/// run all day. And it never exits before the shell, even with nothing to
/// show, because the block kills it by its number, which by then could be
/// somebody else's.
public enum RunningCommand {
    public static let threshold: TimeInterval = 10

    public static func message(line: String, cwd: String?, pids: [Int32], stamp: Int64) -> CommandMessage? {
        guard let label = CommandTrim.label(line) else { return nil }
        var message = CommandMessage(label: label, status: 0, seconds: threshold, cwd: cwd, pids: pids, stamp: stamp)
        message.event = "running"
        return message
    }

    /// Returns when `shell` exits. `announce` is called once, `after` seconds in.
    public static func wait(for shell: pid_t, after: TimeInterval = threshold, announce: () -> Void) {
        let queue = kqueue()
        guard queue >= 0 else { return }
        defer { close(queue) }
        var change = Darwin.kevent(ident: UInt(shell), filter: Int16(EVFILT_PROC), flags: UInt16(EV_ADD), fflags: NOTE_EXIT, data: 0, udata: nil)
        guard kevent(queue, &change, 1, nil, 0, nil) == 0 else { return }
        var event = Darwin.kevent()
        var pause = timespec(tv_sec: Int(after), tv_nsec: Int(after.truncatingRemainder(dividingBy: 1) * 1_000_000_000))
        if kevent(queue, nil, 0, &event, 1, &pause) > 0 { return }
        announce()
        while kevent(queue, nil, 0, &event, 1, nil) < 0, errno == EINTR {}
    }
}
