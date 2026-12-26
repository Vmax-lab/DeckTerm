// Run with node and ssh2 2.0.0 installed. No shell or filesystem access from the client.
const { Server, utils } = require("ssh2");
const crypto = require("node:crypto");
const { spawn } = require("node:child_process");
const keys = utils.generateKeyPairSync("ed25519");
const publicWire = utils.parseKey(keys.public).getPublicSSH();
const pin =
  "SHA256:" + crypto.createHash("sha256").update(publicWire).digest("base64").replace(/=+$/, "");
const server = new Server({ hostKeys: [keys.private] }, (client) => {
  client.on("error", () => {});
  client.on("authentication", (a) => {
    if (a.username !== "fixture") return a.reject();
    if (a.method === "publickey") {
      const key = utils.parseKey(a.key.data);
      if (!a.signature || key.verify(a.blob, a.signature, a.hashAlgo)) return a.accept();
    }
    if (a.method === "password" && a.password === "fixture") return a.accept();
    a.reject(["password", "publickey"]);
  });
  client.on("session", (accept) => {
    let session = accept(),
      width = 0, height = 0, term = "";
    session.on("pty", (accept, _, info) => {
      width = info.cols; height = info.rows; term = info.term || term;
      accept?.();
    });
    session.on("window-change", (accept, _, info) => {
      width = info.cols; height = info.rows; term = info.term || term;
      accept?.();
    });
    session.on("exec", (accept, _, info) => {
      const stream = accept();
      const finish = (code, message) => {
        stream.write(message);
        stream.exit(code);
        stream.end();
      };
      if (info.command.endsWith("; exec agent-deck") && term === "xterm-256color") {
        stream.write(width + "x" + height);
        stream.once("data", buf => finish(0, width + "x" + height + ":" + buf.toString()));
      } else finish(1, JSON.stringify({ error: "rejected" }));
    });
  });
});
const net = require("node:net");
const relayKeys = utils.generateKeyPairSync("ed25519");
const relayPin = "SHA256:" + crypto.createHash("sha256")
  .update(utils.parseKey(relayKeys.public).getPublicSSH()).digest("base64").replace(/=+$/, "");
let forbidden = false;
const relay = new Server({hostKeys: [relayKeys.private]}, client => {
  client.on("error", () => {});
  client.on("authentication", a => {
    if (a.method === "password") forbidden = true;
    if (a.username === "fixture-jump" && a.method === "publickey" &&
      (!a.signature || utils.parseKey(a.key.data).verify(a.blob, a.signature, a.hashAlgo))) return a.accept();
    a.reject(["publickey"]);
  });
  client.on("session", (_, reject) => { forbidden = true; reject(); });
  client.on("tcpip", (accept, reject, address) => {
    if (!["127.0.0.1","127.0.0.2"].includes(address.destIP) ||
        address.destPort !== server.address().port) return reject();
    const remote = net.connect(server.address().port,"127.0.0.1");
    const channel = accept();
    channel.on("error", () => remote.destroy());
    channel.on("close", () => remote.destroy());
    remote.on("error", () => channel.destroy());
    remote.pipe(channel).pipe(remote);
  });
});
server.listen(0, "127.0.0.1", () => relay.listen(0, "127.0.0.1", () => {
  const test = spawn("java", ["-cp", process.env.TEST_CP, "org.deckterm.android.Smoke"], {
    stdio: "inherit",
    env: { ...process.env, MOCK_PIN: pin, MOCK_PORT: String(server.address().port),
      MOCK_RELAY_PIN: relayPin, MOCK_RELAY_PORT: String(relay.address().port) },
  });
  test.on("exit", (code) => {
    server.close();
    relay.close();
    process.exitCode = forbidden ? 1 : (code ?? 1);
  });
}));
setTimeout(() => process.exit(2), 180000).unref();
