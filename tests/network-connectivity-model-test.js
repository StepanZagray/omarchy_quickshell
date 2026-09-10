const assert = require("node:assert/strict")
const model = require("../plugins/panels/network/Model.js")

// Values from the installed Quickshell.Networking NetworkConnectivity enum.
const connectivity = { Unknown: 0, None: 1, Portal: 2, Limited: 3, Full: 4 }

assert.equal(model.nmInternetStatus(connectivity.Portal, connectivity), "portal")
assert.equal(model.nmInternetStatus(connectivity.Full, connectivity), "online")
assert.equal(model.nmInternetStatus(connectivity.Unknown, connectivity), "unknown",
  "a disabled connectivity check must not be reported as either working or broken")
for (const dead of [connectivity.Limited, connectivity.None]) {
  assert.equal(model.nmInternetStatus(dead, connectivity), "offline",
    "a link that carries nothing is the same situation to the user however NetworkManager names it")
}

// The bug this covers: NetworkManager re-checks every 300s by default and calls
// a portal that drops traffic "limited", so the panel cannot wait on it.
assert.equal(model.internetStatus(true, "online", "portal"), "portal",
  "the panel's own probe outranks a NetworkManager verdict of full connectivity")
assert.equal(model.internetStatus(true, "portal", "online"), "portal",
  "a portal seen by either source stands: a missed portal leaves the user with no way in")
assert.equal(model.internetStatus(true, "online", "offline"), "online",
  "one unreachable check host is not proof of an unreachable internet")
assert.equal(model.internetStatus(true, "unknown", "offline"), "offline",
  "with nothing to contradict it, a failed probe does get to say so")
assert.equal(model.internetStatus(true, "portal", ""), "portal",
  "with no probe result yet, NetworkManager still decides")
assert.equal(model.internetStatus(true, "unknown", ""), "unknown")
assert.equal(model.internetStatus(false, "online", "online"), "offline",
  "no link means no internet, whatever either source last said")

assert.deepEqual(
  model.parsePortalProbe("state\tportal\nurl\thttp://gateway.example/login\n"),
  { state: "portal", url: "http://gateway.example/login" },
  "a portal probe carries the sign-in address the gateway redirected to"
)
assert.deepEqual(model.parsePortalProbe("state\tonline\nurl\t\n"), { state: "online", url: "" })
assert.deepEqual(model.parsePortalProbe(""), { state: "", url: "" },
  "a probe that produced nothing must leave the caller's last verdict alone")
assert.deepEqual(model.parsePortalProbe("state\tgibberish\nurl\thttp://x\n"), { state: "", url: "" })

assert.equal(
  model.internetNotice(true, "portal", true),
  "PUBLIC WI-FI · SIGN-IN REQUIRED",
  "an open captive-portal network must identify itself as public Wi-Fi"
)
assert.equal(
  model.internetNotice(true, "portal", false),
  "SIGN-IN REQUIRED",
  "a captive portal on protected Wi-Fi must still show the warning"
)
assert.equal(
  model.internetNotice(true, "offline", true),
  "CONNECTED · NO INTERNET",
  "a link that carries nothing must say so instead of reading as connected"
)
assert.equal(model.internetNotice(true, "online", true), "",
  "a working network stays quiet")
assert.equal(model.internetNotice(true, "unknown", true), "")
assert.equal(model.internetNotice(false, "portal", true), "",
  "a portal verdict must not survive the connection it belonged to")

assert.equal(model.signInLabel("portal", false), "Open the sign-in page")
assert.equal(model.signInLabel("portal", true), "Checking for sign-in…",
  "the banner acknowledges the browser hand-off while it re-probes")
assert.equal(model.signInLabel("offline", false), "Try the sign-in page")
assert.equal(model.barTroubleHint("portal"), "Sign-in required")
assert.equal(model.barTroubleHint("offline"), "No internet")
assert.equal(model.barTroubleHint("online"), "", "a healthy connection earns no bar badge")

assert.equal(
  model.registrationUrl,
  "http://neverssl.com",
  "the registration page must be plain HTTP so a captive portal can intercept it"
)

assert.equal(
  model.signInUrl("http://gateway.example/login"),
  "http://gateway.example/login",
  "the portal's own redirect target is a better destination than the decoy"
)
assert.equal(model.signInUrl(""), "http://neverssl.com")
assert.equal(model.signInUrl("gateway.example/login"), "http://neverssl.com",
  "a probe result that is not a URL must not reach the browser")

assert.deepEqual(
  model.registrationCommand("http://gateway.example/login"),
  ["omarchy-launch-browser", "http://gateway.example/login"],
  "sign-in opens the portal's own page through the omarchy launcher"
)
assert.deepEqual(
  model.registrationCommand(""),
  ["omarchy-launch-browser", "http://neverssl.com"],
  "with no portal address known, the decoy stands in"
)

console.log("network connectivity model tests passed")

// Values from the installed Quickshell.Networking WifiSecurityType enum.
const security = { Wpa2Psk: 3, Wpa2Eap: 2, Owe: 9, Open: 10 }
for (const publicType of [security.Open, security.Owe]) {
  assert.equal(model.isProtected(publicType, security.Open, security.Owe), false,
    "public Wi-Fi, including Enhanced Open (OWE), connects without credentials")
}
for (const protectedType of [security.Wpa2Psk, security.Wpa2Eap]) {
  assert.equal(model.isProtected(protectedType, security.Open, security.Owe), true,
    "password and enterprise networks must still request credentials")
}
const reasons = { NoSecrets: 1, WifiAuthTimeout: 2, WifiNetworkLost: 3 }
assert.equal(model.shouldRepromptPassphrase(reasons.NoSecrets, false, reasons), false,
  "a public network must not open a password prompt after a connection failure")
assert.equal(model.shouldRepromptPassphrase(reasons.WifiAuthTimeout, false, reasons), false)
assert.equal(model.shouldRepromptPassphrase(reasons.NoSecrets, true, reasons), true)
assert.equal(model.shouldRepromptPassphrase(reasons.WifiAuthTimeout, true, reasons), true)
assert.equal(model.shouldRepromptPassphrase(reasons.WifiNetworkLost, true, reasons), false)
assert.equal(model.networkFailureReason(reasons.NoSecrets, reasons, false), "Connection failed")
assert.equal(model.networkFailureReason(reasons.WifiAuthTimeout, reasons, false), "Connection timed out")
assert.equal(model.networkFailureReason(reasons.NoSecrets, reasons, true), "Passphrase required")
console.log("network credential model tests passed")
