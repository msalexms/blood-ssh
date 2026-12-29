# Changelog

## 0.2.4

For Blood 0.0.26. It does the same as 0.2.3, which is the one for Blood 0.0.23.

## 0.2.3

For Blood 0.0.23. It does the same as 0.2.2, which is the one for Blood 0.0.19.

## 0.2.2

- Security: a question for a code (`Passcode`, `One-time password`) could be answered with the password. `Login.asked` leaves it to the person.
- Security: until the server uses its first keys, no message of the login or of a channel is accepted.
- `Login.partly`: for servers that want two things, as a password and a key. What wasn't taken before is tried again.
- `forget` leaves the other hosts of a line in it.
- AES-CTR is about ten times as fast. It still looks nothing up in memory by the key or the data.

## 0.2.1

For Blood 0.0.23. It does the same as 0.2.0, which is the one for Blood 0.0.19.

## 0.2.0

- X11 forwarding: `forward_x11` and `Event.X11`, off unless asked for. The server gets a random
  cookie, which is checked and replaced in each connection.
- `Display` reads `DISPLAY` and finds its cookie in an `.Xauthority` file, and `dial_display` connects.
- `Event` has a new case: a `match` on it without `_` needs an arm for `X11`.
- Fixed: a server that opened a channel with a maximum packet size of 0 could hang the client when
  it sent data. It is now refused.

## 0.1.0

The first version: an SSH 2 client with no external program.

- Key exchange, ciphers, MACs and host keys of today, with strict key exchange and key changes.
- Login with a password, a key, questions or an expired password, and `Login` to try them in order.
- Terminals, commands, subsystems, tunnels both ways, agent forwarding and jump hosts.
- Reads and writes `known_hosts`, and reads OpenSSH, PKCS#8 and PEM private keys.
