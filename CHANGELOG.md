# Changelog

## 0.1.0

The first version: an SSH 2 client with no external program.

- Key exchange, ciphers, MACs and host keys of today, with strict key exchange and key changes.
- Login with a password, a key, questions or an expired password, and `Login` to try them in order.
- Terminals, commands, subsystems, tunnels both ways, agent forwarding and jump hosts.
- Reads and writes `known_hosts`, and reads OpenSSH, PKCS#8 and PEM private keys.
