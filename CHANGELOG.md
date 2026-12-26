# Changelog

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
