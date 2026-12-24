# Builds the example of the README with this checkout, and runs it against a real OpenSSH server
# with a new user and a new key.
set -euo pipefail
repo=$PWD
work=$(mktemp -d)

sudo mkdir -p /run/sshd
sudo useradd -m visitor
password=$(openssl rand -hex 12)
echo "visitor:$password" | sudo chpasswd
ssh-keygen -q -t ed25519 -N '' -f "$work/host"
sudo chown root "$work/host"
sudo /usr/sbin/sshd -f /dev/null -h "$work/host" -p 2222 -o ListenAddress=127.0.0.1 -o UsePAM=yes -o PasswordAuthentication=yes -E "$work/log"
key=$(cut -d' ' -f1,2 "$work/host.pub")

# A program with the README's own steps; only the source of the library is this checkout.
version=$(grep -oP 'version: "\K[^"]+' package.blood)
git tag -f "v$version" > /dev/null
cd "$work"
{
    echo 'Package { name: "app", src: ".", entry: "app.main",'
    awk '/^```blood/ {n++; on=1; next} /^```/ {on=0} on && n==1' "$repo/README.md" | sed "s|https://github.com/msalexms/blood-ssh|file://$repo|"
    echo '}'
} > package.blood

# try KNOWN_HOSTS_LINE PASSWORD: builds the example for this server and runs it.
try() {
    awk '/^```blood/ {n++; on=1; next} /^```/ {on=0} on && n==2' "$repo/README.md" |
        sed -e "s|run(\"example.com\", 22, \"user\", \"password\", \"uname -a\")|run(\"127.0.0.1\", 2222, \"visitor\", \"$2\", \"whoami; uname -s\")|" \
            -e "s|example.com ssh-ed25519 AAAA...|$1|" > app.blood
    blood build app.main -o app
    ./app > out 2> err
}
blood pkg lock

try "[127.0.0.1]:2222 $key" "$password" || { cat out err; sudo cat "$work/log"; exit 1; }
diff out <(printf 'visitor\nLinux\n')
echo "ok: runs a command"

ssh-keygen -q -t ed25519 -N '' -f other
if try "[127.0.0.1]:2222 $(cut -d' ' -f1,2 other.pub)" "$password"; then echo "it trusted another key"; exit 1; fi
grep -q "unknown key" err && [ ! -s out ]
echo "ok: refuses a server with another key"

if try "[127.0.0.1]:2222 $key" "wrong"; then echo "it got in with a wrong password"; exit 1; fi
grep -q "login refused" err && [ ! -s out ]
echo "ok: a wrong password doesn't get in"
