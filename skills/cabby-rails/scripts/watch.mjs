// Subscribes to a signed stream on a Cabby server and prints what arrives, until the first
// broadcast. Needs a Node.js with a global WebSocket.
//
//   node watch.mjs <WebSocket URL> <signed stream name> [seconds]
//
// Exit status: 0 a broadcast arrived; 1 refused, closed or nothing within the time (30 s by
// default); 2 wrong usage.
const [url, signed, seconds = "30"] = process.argv.slice(2);

if (!url || !signed) {
  console.error("usage: node watch.mjs <WebSocket URL> <signed stream name> [seconds]");
  process.exit(2);
}
if (typeof WebSocket !== "function") {
  console.error("this Node.js has no global WebSocket");
  process.exit(2);
}

const identifier = JSON.stringify({ channel: "$pubsub", signed_stream_name: signed });
const ws = new WebSocket(url, ["actioncable-v1-json"]);
const stop = (status, text) => {
  if (text) console.log(text);
  process.exit(status);
};

ws.onmessage = (event) => {
  const frame = JSON.parse(event.data);
  if (frame.type === "ping") return;

  console.log(event.data);
  if (frame.type === "welcome") ws.send(JSON.stringify({ command: "subscribe", identifier }));
  if (frame.type === "confirm_subscription") console.log("subscribed: broadcast now");
  if (frame.type === "reject_subscription" || frame.type === "disconnect") stop(1);
  if ("message" in frame && frame.identifier === identifier) stop(0);
};
ws.onerror = () => stop(1, `could not connect to ${url}`);
ws.onclose = (event) => stop(1, `closed: ${event.code} ${event.reason}`);
setTimeout(() => stop(1, `no broadcast within ${seconds} s`), Number(seconds) * 1000);
