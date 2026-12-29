<p align="center"><img src=".github/header.svg" alt="blood-ssh: SSH 2 client written from the RFCs, with no external program" width="100%"></p>

# blood-ssh

[![BloodPkg](https://bloodpkg.org/badge/msalexms/blood-ssh.svg)](https://bloodpkg.org/pkg/msalexms/blood-ssh/)

[![CI](https://github.com/msalexms/blood-ssh/actions/workflows/test.yml/badge.svg?branch=main)](https://github.com/msalexms/blood-ssh/actions/workflows/test.yml) [![Release](https://img.shields.io/github/v/release/msalexms/blood-ssh?color=d3202f)](https://github.com/msalexms/blood-ssh/releases) ![Blood 0.0.23](https://img.shields.io/badge/Blood-0.0.23-d3202f) ![Platforms: Linux, Windows](https://img.shields.io/badge/platform-Linux%20%7C%20Windows-grey) [![Licence: MIT](https://img.shields.io/badge/licence-MIT-grey)](LICENSE)

**An SSH 2 client for Blood, written from the RFCs.**

It has its own key exchange, ciphers, logins and channels, for terminals, commands, SFTP, tunnels and
jump hosts. It runs no `ssh` program, links no C library and has no dependencies. The protocol does no
I/O of its own, so it works over a socket, inside another connection or in a test.

Requires Blood 0.0.23. With Blood 0.0.19, use [`v0.2.2`](https://github.com/msalexms/blood-ssh/tree/v0.2.2). Blood is pre-alpha, so expect this library to change with it.

> Nobody has audited this code, nor the cryptography of Blood's standard library that it uses.
> Think twice before trusting it with servers that matter.

## Features

- Password, public key, keyboard-interactive and expired-password logins, and `Login` to try several in order.
- Terminals, commands and subsystems such as `sftp`, several channels on one connection.
- Tunnels in both directions, agent and X11 forwarding, and jump hosts (`Route`, as `ssh -J`).
- Reads and writes OpenSSH `known_hosts`, including hashed names and revoked keys.
- Reads Ed25519, ECDSA and RSA private keys in OpenSSH, PKCS#8 and PEM files.
- Strict key exchange, and new keys after 1 GiB or 2^31 packets, or when you call `rekey`.
- Flow control you can steer: `waiting` and `hold`.

## Install

In your `package.blood`:

```blood
deps: [
    Dep { name: "ssh", source: .Git { url: "https://github.com/msalexms/blood-ssh", tag: "v0.2.3" }, caps: [.Net, .Random] }
]
```

Then run `blood pkg lock`.

## Quick start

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
                .LoginRefused { methods, partial } => {
                    let more = if partial { login.partly(mut client, methods.view_of())? } else { login.refused(mut client, methods.view_of())? }
                    if !more { fail ssh.SshError.Transport { message: "login refused" } }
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
events.

## Guide

### The server's key

After the key exchange comes `Event.HostKey`. Compare the key with what you know (`known` answers
`Unknown`, `Trusted`, `Changed` or `Revoked`) and call `trust` only if it is right; nothing else goes
on until then. `known_types` in `Options` asks the server first for the types of key you already have.

### Files

For files, open the `sftp` subsystem and give its channel to
[blood-sftp](https://github.com/msalexms/blood-sftp) as a `Stream`: it has
[a whole example](https://github.com/msalexms/blood-sftp/tree/main/examples/over_ssh).

### X11 programs

X11 forwarding is off unless you call `forward_x11`, before `shell` or `exec`:

```blood
let display = ssh.Display.parse(":0")? // the text of DISPLAY
let cookie = display.cookie(xauthority, computer)? ?? [] // the bytes of .Xauthority, this computer's name
client.forward_x11(channel, ssh.X11 { screen: display.screen, cookie })?
```

The server gets a random cookie, never yours. Each program that connects with it arrives as
`Event.X11`, an open channel: connect to the display with `dial_display`, and pass the data both ways
as with a tunnel. Your cookie is already in the first `Event.Data`. If the display doesn't answer,
`close` the channel. A connection with another cookie is closed and you aren't told.

> A program that reaches your display can read the keyboard and the screen of the others. Forward X11
> only to servers that you trust.

## API

| Area | API |
| --- | --- |
| Connection | `Client.new`, `receive`, `take_output`, `next_event`, `ping`, `rekey`, `disconnect` |
| About it | `server`, `algorithms`, `session_id`, `is_logged_in` |
| Server's key | `Event.HostKey` and `trust`; `known`, `known_types`, `known_line`, `forget` for `known_hosts` files |
| Login | `login_password`, `login_key`, `login_interactive` and `answer`, `login_new_password`, `login_none` |
| Login in order | `Login` tries each `Way` that the server takes, and says when to ask the person |
| Keys | `PrivateKey.parse`, `PublicKey.parse_line`, `line`, `fingerprint`, `sign`, `verify` |
| Programs | `open_session`, then `pty`, `variable`, `shell`, `exec` or `subsystem`; `resize`, `signal` |
| Data | `send`, `finish`, `close`; `waiting` and `hold` to not run ahead of the other side |
| Tunnels | `open_direct`, `listen` and `stop_listening` with `Event.Incoming` |
| Agent | `forward_agent` and `Event.Agent`: you connect the channel to your agent |
| X11 | `forward_x11` and `Event.X11`; `Display.parse`, `cookie`, `address` and `socket`, and `dial_display` |
| Jump hosts | `Route`: each connection goes inside the one before, as `ssh -J` |
| Socket | `dial`, or your own |

## Platforms

| System | How it is tested |
| --- | --- |
| Linux | every change runs the tests and the example above against OpenSSH; not yet every algorithm, a tunnel or a jump host |
| Windows | by hand against OpenSSH 9.7 and [AsyncSSH](https://github.com/ronf/asyncssh), with every algorithm below but `hmac-sha1-etm` and P-384 host keys |

X11 forwarding is tested only against a server and X11 programs made up by the tests, not yet with
OpenSSH or a real display. `dial_display` is tested over TCP, not yet with a display's socket file.

## Standards

Algorithms offered, the preferred one first:

| | |
| --- | --- |
| Key exchange | `curve25519-sha256` (also as `@libssh.org`), `ecdh-sha2-nistp256`, `384` and `521`, `diffie-hellman-group16-sha512`, `group18-sha512`, `group-exchange-sha256`, `group14-sha256` |
| Host keys and user keys | `ssh-ed25519`, `ecdsa-sha2-nistp256`, `384` and `521`, `rsa-sha2-512`, `rsa-sha2-256` |
| Ciphers | `chacha20-poly1305@openssh.com`, `aes256-gcm@openssh.com`, `aes128-gcm@openssh.com`, `aes256-ctr`, `aes192-ctr`, `aes128-ctr` |
| MACs, for the `-ctr` ciphers | `hmac-sha2-256-etm@openssh.com`, `hmac-sha2-512-etm@openssh.com`, `hmac-sha2-256`, `hmac-sha2-512`, `hmac-sha1-etm@openssh.com`, `hmac-sha1` |
| Compression | `none` |

| Document | What it is used for |
| --- | --- |
| [RFC 4250](https://www.rfc-editor.org/rfc/rfc4250), [4251](https://www.rfc-editor.org/rfc/rfc4251) | numbers, architecture and data types |
| [RFC 4252](https://www.rfc-editor.org/rfc/rfc4252) | login: `none`, `password` and `publickey`; not `hostbased` |
| [RFC 4253](https://www.rfc-editor.org/rfc/rfc4253) | transport |
| [RFC 4254](https://www.rfc-editor.org/rfc/rfc4254) | sessions, pseudo-terminals, TCP and X11 forwarding |
| [X Window System Protocol](https://www.x.org/releases/X11R7.7/doc/xproto/x11protocol.txt) | the first packet of an X11 connection, in both byte orders, to check and change its cookie |
| [RFC 4256](https://www.rfc-editor.org/rfc/rfc4256) | keyboard-interactive |
| [RFC 4344](https://www.rfc-editor.org/rfc/rfc4344) | counter mode, and when to change keys |
| [RFC 4419](https://www.rfc-editor.org/rfc/rfc4419), [5656](https://www.rfc-editor.org/rfc/rfc5656), [8268](https://www.rfc-editor.org/rfc/rfc8268), [8731](https://www.rfc-editor.org/rfc/rfc8731) | group exchange (2048 to 8192 bits), ECDH and ECDSA on the NIST curves, fixed groups 14, 16 and 18, Curve25519 |
| [RFC 8308](https://www.rfc-editor.org/rfc/rfc8308), [8332](https://www.rfc-editor.org/rfc/rfc8332), [8709](https://www.rfc-editor.org/rfc/rfc8709) | extension negotiation (`server-sig-algs`), RSA with SHA-2, Ed25519 |
| [RFC 6668](https://www.rfc-editor.org/rfc/rfc6668) | HMAC with SHA-2 |
| [RFC 6979](https://www.rfc-editor.org/rfc/rfc6979) | ECDSA signatures without random numbers |
| [RFC 9142](https://www.rfc-editor.org/rfc/rfc9142) | which key exchanges are still advisable |
| [OpenSSH's PROTOCOL](https://github.com/openssh/openssh-portable/blob/master/PROTOCOL) | its AES-GCM and ChaCha20 ciphers, its `-etm` MACs, strict key exchange (against Terrapin), keepalive and agent forwarding |
| [PROTOCOL.key](https://github.com/openssh/openssh-portable/blob/master/PROTOCOL.key), [RFC 5958](https://www.rfc-editor.org/rfc/rfc5958), [8018](https://www.rfc-editor.org/rfc/rfc8018), [5915](https://www.rfc-editor.org/rfc/rfc5915) | private key files: OpenSSH, PKCS#8 (also encrypted with PBES2), EC |

What the RFCs name and this library leaves out on purpose, because it is no longer safe: `3des-cbc`
and the other CBC ciphers, `ssh-dss`, `ssh-rsa` signatures with SHA-1 and the SHA-1 key exchanges.
A server that has nothing newer is refused.

## Limits

- Client only.
- No compression, certificates, host-based login, post-quantum key exchange, PuTTY
  key files or hardware keys. `@cert-authority` lines of `known_hosts` are skipped.
- It doesn't talk to `ssh-agent` to log in: it uses the key files you give it.
- X11 only with `MIT-MAGIC-COOKIE-1`, and at most 64 connections that haven't shown their cookie yet.
  They don't expire, as `Client` has no clock. There is no untrusted mode, as in `ssh -X`.
- `Display.cookie` doesn't look names up: for a display on another computer, give its address.
- RSA keys from 2048 to 16384 bits.

## Development

```sh
blood test
```

## Related

- [blood-sftp](https://github.com/msalexms/blood-sftp): SFTP over a channel of this library.
- [blood-tunnel](https://github.com/msalexms/blood-tunnel): reads `-L` style forwarding rules.
- [blood-credentials](https://github.com/msalexms/blood-credentials): keeps passwords and passphrases in the system's keyring.

## Licence

MIT, see [LICENSE](LICENSE).
