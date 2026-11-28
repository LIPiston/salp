# salp patch on dartssh2 4.1.0 (MIT)

Preserve SFTP path bytes: incoming SftpName retains filenameBytes/longnameBytes. Path request fields accept String (UTF-8) or Uint8List (byte exact). Added absoluteBytes and renameNoReplace; readdir closes handles when cancelled. Display strings must never be reused as remote operation paths. Other SSH functionality is upstream. Tests: apps/salp/test/sftp_bytes_test.dart plus local OpenSSH integration.

## Guarded terminal writes

`SSHChannel.writeGuarded(bytes, authorize)` waits for SSH window credit while
rechecking application authority, checks before each SSH packet, and expires
within eight seconds. Terminal input uses this path exclusively, avoiding both
the unbounded stdin stream queue and the upstream socket flush/send race. It does
not prove remote execution; completion only means packets were submitted to the
transport. Unsent bytes are not resumed after locking. Callers must not mix this
path with the unguarded channel sink. Covered by `guarded_ssh_write_test.dart`
and the real MCP→SSH terminal fixture.

## SFTP timeouts

Handshake and individual requests expire after 15 seconds (configurable through `SftpClient.requestTimeout`). Expiration closes only this SFTP channel and fails all waiting requests, including future handle cleanup; it never retries a potentially executed remote operation. This bounds stalled transfer cleanup without killing other SSH channels. Tests: `sftp_timeout_test.dart`; real 100-file batch, cancellation and retry in `ssh_integration_test.dart`.

Structured MCP channels: `SSHClient.execute` accepts an optional authorization callback before channel open and exact exec dispatch. `SSHClient.sftp` checks subsystem acceptance and forwards optional authorization to `SftpClient`, which serializes complete packets and uses guarded SSH writes across transport window waits. Invalid authorization terminates only that SFTP channel.

Request deadlines now include guarded SSH send-window waits, with reply errors observed immediately. Session channel open, exec setup and SFTP subsystem setup are bounded (20 seconds by default); abandoned open IDs are retained until a late response can safely close that channel. At most64 pending/abandoned opens prevent unbounded accumulation. Application exec/SFTP use these native deadlines rather than detached Future.timeout calls. Tested with delayed replies from real OpenSSH and a zero-window protocol fixture.

## Opening-session authorization

`SSHClient.shell` accepts an optional `authorize` callback and checks it before
opening a channel, after waiting for the channel, immediately before sending the
shell request, and after setup. Rejection destroys the newly opened channel.
`run` and `runWithResult` forward the same optional callback to the existing
guarded `execute` path, including its check after channel-open waits and before
command dispatch. salp passes its captured terminal generation and MCP authority
through this path for shell startup and Mosh bootstrap; closing a connecting tab
or revoking an MCP caller cannot authorize a later startup request. This does not
undo a shell or command already dispatched while authorized. Real OpenSSH
regression coverage is in `ssh_connection_cancel_test.dart`, run alone through
`tool/verify_ssh.py` because it observes the disposable fixture's agent socket.

## Strict atomic SFTP replacement

`SftpClient.renameAtomic` requires the server to advertise version `1` of
`posix-rename@openssh.com` and sends exactly that extension request. Missing or
incompatible support fails explicitly; extension errors do not fall back to
standard rename and no request is automatically retried. Existing `rename` and
`renameNoReplace` behavior remains unchanged. MCP uses this strict path only
after explicit overwrite approval and no-follow checks of the source and target
types (regular files or symbolic links); it never removes a destination before
publishing. Results report overwrite permission rather than claiming a target
existed across the lstat/rename race. Real OpenSSH coverage is in
`mcp_overwrite_test.dart`, including deliberately absent/incompatible advertised
extension metadata and preservation of both paths on failure.

## SFTP lifecycle and packet authorization

`SftpClient.done` completes normally when the subsystem terminates, including
local close, handshake/request timeout, channel EOF and protocol errors.
`isClosed` exposes that terminal state; individual requests still retain their
original errors. Applications can observe an idle subsystem ending without
waiting for another request or for the entire SSH transport to finish.

The optional `captureAuthorization` callback captures a check for each packet
before it enters the serialized send queue. The same captured check runs at
every guarded transport write, including after SSH window waits. This prevents
a packet authorized before locking from becoming eligible again after unlock.
`SSHClient.sftp` forwards the callback; consumers that only pass `authorize`
keep their existing behavior. Rejection terminates the subsystem and does not
retry a packet. Tests: `sftp_lifecycle_test.dart`, `sftp_reconnect_test.dart`,
and the native `sftp_reconnect_visual_test.dart` using disposable OpenSSH.
