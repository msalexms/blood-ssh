# blood-ssh

**SSH 2 for Blood, written from the RFCs.** A client with its own key exchange, ciphers, logins and channels: terminals, commands, SFTP, tunnels and jump hosts. It runs no `ssh` program and links no C library. No dependencies.

Requires Blood 0.0.19. Blood is pre-alpha, so expect this library to change with it.

> Nobody has audited this code, nor the cryptography of Blood's standard library that it uses.
> Think twice before trusting it with servers that matter.

## Install

In your `package.blood`:

```blood
deps: [
    Dep { name: "ssh", source: .Git { url: "https://github.com/msalexms/blood-ssh", tag: "v0.1.0" }, caps: [.Net, .Random] }
]
```

Then run `blood pkg lock`.

## Use

This runs a command on a server and prints what it says:

```blood
namespace app

pub fn main() -> u8 {
    provide { std.sys.Host } {
        let problem = try {
            run("example.com", 22, "user", "password", "uname -a")?
            return 0
        } catch {
            ssh.SshError.HostKey { message } => message,
            ssh.SshError.Transport { message } => message,
            _ => "the connection failed",
        }
        std.sys.Stdio.eprintln(problem)
    }
    1
}

fn run(host: str, port: u32, user: str, password: str, command: str) needs { std.sys.Net, std.sys.Dns, std.sys.Random, std.sys.Stdio } fails { ssh.SshError, std.sys.IoError } {
    let trusted = "example.com ssh-ed25519 AAAA..." // the text of a known_hosts file
    let socket = ssh.dial(host, port, 10000)?
    defer { let _ = try { std.sys.Net.close(move socket)?; true } catch { _ => false } }
    let client = ssh.Client.new(ssh.Options { known_types: ssh.known_types(trusted, host, port) })?
    let login = ssh.Login.new(user, [ssh.Way.Password { password: password.clone() }])
    let input = std.bytes.Bytes.new()
    loop {
        loop {
            let .Some(event) = client.next_event()? else { break }
            match event {
                .HostKey { key } => {
                    if ssh.known(trusted, host, port, key) is .Trusted { client.trust()? }
                    else { fail ssh.SshError.HostKey { message: "unknown key ${key.fingerprint()}" } }
                },
                .Ready => login.start(mut client)?,
                .LoginRefused { methods, .. } => {
                    if !login.refused(mut client, methods.view_of())? { fail ssh.SshError.Transport { message: "login refused" } }
                },
                .Questions { questions, .. } => {
                    if !login.asked(mut client, questions.view_of())? { fail ssh.SshError.Transport { message: "the server asks for more" } }
                },
                .LoggedIn => {
                    let channel = client.open_session()?
                    client.exec(channel, command)?
                },
                .Data { bytes, .. } => std.sys.Stdio.write_out(bytes.view_of())?,
                .Closed { .. } => return,
                _ => {},
            }
        }
        let output = client.take_output()
        if output.len() > 0 { std.sys.Net.send(socket, output.view_of())? }
        input.clear()
        if std.sys.Net.recv_upto(socket, mut input, 65536)? == 0 { return }
        client.receive(input.view_of())?
    }
}
```

`Client` does no I/O: you give it the bytes that arrive, send the ones it gives, and look at its
events. It works the same over a socket, inside another connection or in a test.

## API

| Area | API |
| --- | --- |
| Connection | `Client.new`, `receive`, `take_output`, `next_event`, `ping`, `rekey`, `disconnect` |
| Server's key | `Event.HostKey` and `trust`; `known`, `known_types`, `known_line`, `forget` for `known_hosts` files |
| Login | `login_password`, `login_key`, `login_interactive` and `answer`, `login_new_password`, `login_none` |
| Login in order | `Login` tries each `Way` that the server takes, and says when to ask the person |
| Keys | `PrivateKey.parse`, `PublicKey.parse_line`, `line`, `fingerprint`, `sign`, `verify` |
| Programs | `open_session`, then `pty`, `variable`, `shell`, `exec` or `subsystem`; `resize`, `signal` |
| Data | `send`, `finish`, `close`; `waiting` and `hold` to not run ahead of the other side |
| Tunnels | `open_direct`, `listen` and `stop_listening` with `Event.Incoming` |
| Agent | `forward_agent` and `Event.Agent`: you connect the channel to your agent |
| Jump hosts | `Route`: each connection goes inside the one before, as `ssh -J` |
| Socket | `dial`, or your own |

For files, open the `sftp` subsystem and give its channel to
[blood-sftp](https://github.com/msalexms/blood-sftp) as a `Stream`: it has
[a whole example](https://github.com/msalexms/blood-sftp/tree/main/examples/over_ssh).

## Algorithms

| | Offered, the preferred one first |
| --- | --- |
| Key exchange | `curve25519-sha256`, `ecdh-sha2-nistp256`, `384` and `521`, `diffie-hellman-group16-sha512`, `group18-sha512`, `group-exchange-sha256`, `group14-sha256` |
| Host keys | `ssh-ed25519`, `ecdsa-sha2-nistp256`, `384` and `521`, `rsa-sha2-512`, `rsa-sha2-256` |
| Ciphers | `chacha20-poly1305@openssh.com`, `aes256-gcm@openssh.com`, `aes128-gcm@openssh.com`, `aes256-ctr`, `aes192-ctr`, `aes128-ctr` |
| MACs | `hmac-sha2-256` and `512`, `hmac-sha1`, each also as `-etm@openssh.com` |

Private keys: Ed25519, ECDSA and RSA, in OpenSSH, PKCS#8 and PEM files, with or without a
passphrase. RSA from 2048 bits.

## Standards

| Document | What it is |
| --- | --- |
| [RFC 4250](https://www.rfc-editor.org/rfc/rfc4250) to [4254](https://www.rfc-editor.org/rfc/rfc4254) | numbers, architecture, login, transport and channels |
| [RFC 4256](https://www.rfc-editor.org/rfc/rfc4256) | keyboard-interactive |
| [RFC 4344](https://www.rfc-editor.org/rfc/rfc4344) | counter mode, and when to change keys |
| [RFC 4419](https://www.rfc-editor.org/rfc/rfc4419), [8268](https://www.rfc-editor.org/rfc/rfc8268), [5656](https://www.rfc-editor.org/rfc/rfc5656), [8731](https://www.rfc-editor.org/rfc/rfc8731) | key exchanges |
| [RFC 8308](https://www.rfc-editor.org/rfc/rfc8308), [8332](https://www.rfc-editor.org/rfc/rfc8332), [8709](https://www.rfc-editor.org/rfc/rfc8709) | extension negotiation, RSA with SHA-2, Ed25519 |
| [RFC 9142](https://www.rfc-editor.org/rfc/rfc9142) | which key exchanges are still advisable |
| [OpenSSH's PROTOCOL](https://github.com/openssh/openssh-portable/blob/master/PROTOCOL) | its ciphers and MACs, strict key exchange (against Terrapin), keepalive and agent forwarding |

What the RFCs name and this library leaves out on purpose, because it is no longer safe: `3des-cbc`
and the other CBC ciphers, `ssh-dss`, `ssh-rsa` signatures with SHA-1 and the SHA-1 key exchanges.
A server that has nothing newer is refused.

## Limits

- Client only.
- No compression, certificates, host-based login, X11 forwarding, post-quantum key exchange, PuTTY
  key files or hardware keys.
- It doesn't talk to `ssh-agent` to log in: it uses the key files you give it.
- Tested by hand on Windows against OpenSSH 9.7 and [AsyncSSH](https://github.com/ronf/asyncssh), with
  every algorithm above but `hmac-sha1-etm` and P-384 host keys. On Linux, every change runs the tests and the example above against OpenSSH,
  but not yet every algorithm, a tunnel or a jump host.

## Develop

```sh
blood test
```

## License

MIT, see [LICENSE](LICENSE).
