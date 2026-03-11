<h1 align="center">
  <br>
  Privacy Toggles
  <br>
</h1>

<p align="center">
  <strong>Outbound telemetry control for macOS</strong>
  <br>
  One dashboard. 61 toggles. Zero outbound data you didn&rsquo;t approve.
</p>

<p align="center">
  <a href="#quickstart">Quickstart</a>&ensp;&middot;&ensp;
  <a href="#screenshots">Screenshots</a>&ensp;&middot;&ensp;
  <a href="#how-it-works">Architecture</a>&ensp;&middot;&ensp;
  <a href="#security-model">Security</a>&ensp;&middot;&ensp;
  <a href="#toggle-registry">Registry</a>
</p>

---

Privacy Toggles is a two-process, privilege-separated system that gives you a single web dashboard and menu&nbsp;bar app to control every piece of telemetry, analytics, and phone-home behavior on your Mac&hairsp;&mdash;&hairsp;from Apple&rsquo;s own diagnostics daemons to third-party apps like ChatGPT, Teams, and Adobe&nbsp;CC.

<dl>
  <dt>26 blockable endpoints</dt>
  <dd>DNS sinkhole via <code>/etc/hosts</code> with atomic writes and tagged lines</dd>
  <dt>14 toggle switches</dt>
  <dd><code>defaults</code>, <code>launchctl</code>, <code>spctl</code>, and <code>systemsetup</code> commands</dd>
  <dt>13 categories</dt>
  <dd>Apple, iCloud, Google, Microsoft, OpenAI, Anthropic, Adobe, Zoom, and more</dd>
</dl>

## Screenshots

<table>
  <tr>
    <td align="center" width="55%">
      <img src="assets/web-page-app.png" alt="Privacy Toggles web dashboard" width="100%">
      <br>
      <sub>Web dashboard &mdash; Aqua-style System Preferences UI at <kbd>127.0.0.1:9470</kbd></sub>
    </td>
    <td align="center" width="45%">
      <img src="assets/menu-bar-app.png" alt="Privacy Toggles menu bar app" width="100%">
      <br>
      <sub>Menu bar app &mdash; quick block/unblock from the status bar</sub>
    </td>
  </tr>
</table>

## Quickstart

```bash
git clone https://github.com/johnzfitch/privacy-toggles.git
cd privacy-toggles
./Scripts/install.sh
```

Then open <kbd>http://127.0.0.1:9470</kbd> in your browser.

> [!IMPORTANT]
> Requires macOS Sequoia or later, SIP status doesn&rsquo;t matter.
> The install script needs <code>sudo</code> to place the root daemon.

### Restart &amp; Troubleshooting

```bash
# Restart the daemon (root)
sudo launchctl kickstart -k system/com.privacy.togglesd

# Restart the HTTP server (user)
launchctl kickstart -k gui/$(id -u)/com.privacy.server

# If kickstart fails, bootstrap instead
sudo launchctl bootstrap system/ /Library/LaunchDaemons/com.privacy.togglesd.plist
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.privacy.server.plist

# Check status
sudo launchctl print system/com.privacy.togglesd
launchctl print gui/$(id -u)/com.privacy.server

# View logs
tail -f /var/log/privacy-togglesd.log      # daemon
tail -f /tmp/privacy-server.log            # server
```

## How It Works

Privacy Toggles uses strict privilege separation. No single process has both network access and root&nbsp;privileges.

```
┌──────────────────────────────────────────────────────────────────┐
│                         YOUR MAC                                 │
│                                                                  │
│  ┌─────────────────────┐      ┌─────────────────────────────┐   │
│  │   Browser / Menu    │ HTTP │    privacy-server            │   │
│  │   Bar App           │─────▶│    Hummingbird HTTP          │   │
│  │                     │      │    LaunchAgent (user)        │   │
│  │   127.0.0.1:9470    │      │    NO root privileges       │   │
│  └─────────────────────┘      └──────────────┬──────────────┘   │
│                                              │                   │
│                                    AF_UNIX socket                │
│                               /var/run/privacy-toggles.sock      │
│                                    getpeereid() auth             │
│                                              │                   │
│                               ┌──────────────▼──────────────┐   │
│                               │    privacy-togglesd          │   │
│                               │    POSIX sockets only        │   │
│                               │    LaunchDaemon (root)       │   │
│                               │    ZERO network access       │   │
│                               │    269 KB binary             │   │
│                               └──┬───────┬───────┬──────────┘   │
│                                  │       │       │               │
│                          ┌───────┘       │       └───────┐      │
│                          ▼               ▼               ▼      │
│                    ┌───────────┐  ┌────────────┐  ┌──────────┐  │
│                    │/etc/hosts │  │  defaults   │  │launchctl │  │
│                    │atomic     │  │  write      │  │load/     │  │
│                    │write+tag  │  │  allowlist  │  │unload    │  │
│                    └───────────┘  └────────────┘  └──────────┘  │
│                                                                  │
│              ╔══════════════════════════════════════════╗        │
│              ║  NO outbound connections. Ever.          ║        │
│              ║  All operations are local filesystem     ║        │
│              ║  and system configuration changes.       ║        │
│              ╚══════════════════════════════════════════╝        │
└──────────────────────────────────────────────────────────────────┘
```

### Data Flow

```
   User clicks "Block analyticsd"
          │
          ▼
   Browser ──POST /api/toggle/analyticsd──▶ privacy-server (:9470)
                                                    │
                                          validate request
                                          (is it in registry?)
                                                    │
                                                    ▼
                                           DaemonClient.send()
                                           ┌────────────────────┐
                                           │ AF_UNIX socket     │
                                           │ Length-prefixed JSON│
                                           │ 4-byte header      │
                                           └────────┬───────────┘
                                                    │
                                                    ▼
                                           privacy-togglesd (root)
                                           ┌────────────────────┐
                                           │ 1. getpeereid()    │
                                           │    UID/GID check   │
                                           │ 2. Parse command   │
                                           │ 3. Check allowlist │
                                           │ 4. Execute:        │
                                           │    write /etc/hosts│
                                           │    flush DNS cache │
                                           │ 5. Return success  │
                                           └────────────────────┘
```

<dl>
  <dt><code>privacy-server</code></dt>
  <dd>User-level HTTP server (<a href="https://github.com/hummingbird-project/hummingbird">Hummingbird&nbsp;2</a>). Serves the Aqua-style frontend, proxies commands to the daemon over a Unix socket. Runs as your user via <code>LaunchAgent</code>. <strong>Cannot modify system files.</strong></dd>

  <dt><code>privacy-togglesd</code></dt>
  <dd>Root daemon with <strong>zero external dependencies</strong> (269&hairsp;KB binary). Validates every command against compile-time allowlists before executing. Authenticates peers via <code>getpeereid()</code>. Runs as root via <code>LaunchDaemon</code>. <strong>Makes zero network connections.</strong></dd>

  <dt><code>MenuBar.app</code></dt>
  <dd>Lightweight <code>NSStatusItem</code> menu bar app. Communicates directly with the daemon over the same Unix socket. Quick block/unblock without opening a browser.</dd>
</dl>

## Security Model

> [!WARNING]
> This tool modifies system files (<code>/etc/hosts</code>) and runs a root daemon.
> Review the source before installing.

### Independent Operation &mdash; No Internet Control

Privacy Toggles does **not** proxy, intercept, or inspect your network traffic. It has **no VPN**, **no firewall rules routing through it**, and **no MITM capability**. It operates entirely through local system configuration:

```
┌─────────────────────────────────────────────────────────────────┐
│                    WHAT THIS TOOL DOES                           │
│                                                                  │
│    /etc/hosts    ──▶  0.0.0.0 pancake.apple.com                 │
│    defaults      ──▶  DiagnosticDataSharing = false             │
│    launchctl     ──▶  unload com.adobe.crashreporter            │
│                                                                  │
│    Local config changes. That's it.                              │
│    Your traffic never touches our code.                          │
├─────────────────────────────────────────────────────────────────┤
│                    WHAT THIS TOOL DOES NOT DO                    │
│                                                                  │
│    ✗  No VPN or network proxy                                   │
│    ✗  No TLS interception or certificate injection              │
│    ✗  No traffic inspection or logging                          │
│    ✗  No outbound connections from any component                │
│    ✗  No cloud service, no accounts, no telemetry of its own    │
│    ✗  No kernel extensions or system extensions                 │
└─────────────────────────────────────────────────────────────────┘
```

### Trust Boundaries

```
┌────────────────────────────────────────────────────────────┐
│  TRUST BOUNDARY: Root Daemon (privacy-togglesd)            │
│                                                            │
│  Inputs:  Unix socket only (no TCP, no UDP, no network)    │
│  Auth:    getpeereid() → uid 0 or gid 20 (staff)          │
│  Writes:  /etc/hosts (atomic: tmp + rename, tagged lines)  │
│  Execs:   defaults, launchctl, spctl, systemsetup          │
│  Scope:   Compile-time allowlists ONLY                     │
│           Cannot write arbitrary domains, keys, or labels  │
│                                                            │
│  ┌──────────────────────────────────────────────────────┐  │
│  │  Allowlist enforcement                               │  │
│  │                                                      │  │
│  │  domains:   pancake.apple.com ✓  evil.com ✗          │  │
│  │  defaults:  com.apple.CrashReporter ✓  other ✗      │  │
│  │  labels:    com.adobe.crashd ✓  com.evil.x ✗        │  │
│  └──────────────────────────────────────────────────────┘  │
├────────────────────────────────────────────────────────────┤
│  TRUST BOUNDARY: HTTP Server (privacy-server)              │
│                                                            │
│  Listens: 127.0.0.1:9470 only (localhost, not 0.0.0.0)    │
│  Runs as: Your user (not root)                             │
│  Cannot:  Write /etc/hosts, execute privileged commands    │
│  Can:     Forward validated requests to daemon socket      │
│           Execute user-level defaults write                 │
└────────────────────────────────────────────────────────────┘
```

### Post-Quantum Secure by Design

Privacy Toggles doesn&rsquo;t rely on cryptographic protocols that could be weakened by quantum computing advances. There are no TLS certificates, no encrypted channels, no key exchanges, and no signatures to break:

<dl>
  <dt>No cryptographic attack surface</dt>
  <dd>The daemon communicates over a Unix domain socket (<code>AF_UNIX</code>), which is a kernel-mediated IPC mechanism. Authentication uses <code>getpeereid()</code>&hairsp;&mdash;&hairsp;a kernel syscall that returns the peer&rsquo;s UID/GID from the socket credential structure. No keys, no certificates, no hashes to attack.</dd>

  <dt>Kernel-enforced authentication</dt>
  <dd>Socket permissions (<code>root:staff 0660</code>) and <code>getpeereid()</code> are enforced by the XNU kernel. An attacker would need kernel-level access to forge credentials&hairsp;&mdash;&hairsp;at which point they already own the machine.</dd>

  <dt>No remote attack surface</dt>
  <dd>The daemon binds to a filesystem path (<code>/var/run/privacy-toggles.sock</code>), not a network port. It cannot be reached from another machine, another network, or the internet. Quantum or classical&hairsp;&mdash;&hairsp;there is no wire to tap.</dd>
</dl>

### Security Summary

| Property | Guarantee |
|:---------|:----------|
| Network exposure | **None.** Daemon listens on Unix socket only. Server listens on <code>127.0.0.1</code> only. |
| Privilege separation | HTTP server (user) cannot modify system files. Must request via daemon (root). |
| Input validation | Compile-time allowlists. Daemon rejects any domain, key, or label not in the fixed set. |
| Authentication | <code>getpeereid()</code> on every connection. Rejects unauthorized UIDs. |
| File integrity | <code>/etc/hosts</code> writes use atomic temp&thinsp;+&thinsp;rename. Tagged with <code># privacy-toggles:managed</code>. |
| Cryptographic dependencies | **None.** No TLS, no certificates, no keys. Immune to cryptanalytic attacks. |
| Telemetry | **None.** The tool that blocks telemetry does not itself phone home. |

## Toggle Registry

### Blockable Items <small>&mdash; DNS sinkhole via <code>/etc/hosts</code></small>

<table>
  <thead>
    <tr>
      <th align="left">Category</th>
      <th align="left">Items</th>
      <th align="left">Domains Blocked</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td><strong>Apple Diagnostics</strong></td>
      <td>analyticsd, rtcreporting</td>
      <td>pancake.apple.com, metrics.apple.com, gateway-oblivious.apple.com</td>
    </tr>
    <tr>
      <td><strong>Apple Cloud&thinsp;/&thinsp;AI</strong></td>
      <td>cloudtelemetry, pcc, modelcatalog, biome, fedstats</td>
      <td>gateway-oblivious.apple.com, metrics.icloud.com, ml.cdn-apple.com, api.apple-cloudkit.com, apple-relay.apple.com</td>
    </tr>
    <tr>
      <td><strong>Spotlight&thinsp;/&thinsp;Siri</strong></td>
      <td>suggestd</td>
      <td>api-glb-ausw2c.smoot.apple.com, api.smoot.apple.com</td>
    </tr>
    <tr>
      <td><strong>Security</strong></td>
      <td>xprotect</td>
      <td>mesu.apple.com, xprotect.apple.com, swdist.apple.com</td>
    </tr>
    <tr>
      <td><strong>iCloud</strong></td>
      <td>icloud-all</td>
      <td>api.apple-cloudkit.com, gateway.icloud.com, www.icloud.com</td>
    </tr>
    <tr>
      <td><strong>Anthropic</strong></td>
      <td>claude-api, claude-sentry, claude-updates, claude-crx</td>
      <td>api.anthropic.com, o1158394.ingest.us.sentry.io, downloads.claude.ai, clients2.google.com</td>
    </tr>
    <tr>
      <td><strong>OpenAI</strong></td>
      <td>chatgpt-api, chatgpt-sentry, chatgpt-segment, chatgpt-datadog</td>
      <td>api.openai.com, o33249.ingest.us.sentry.io, api.segment.io, browser-intake-datadoghq.com</td>
    </tr>
    <tr>
      <td><strong>Google</strong></td>
      <td>helium-uma, helium-variations, helium-safebrowsing, antigravity-shipit, firebase</td>
      <td>clientservices.googleapis.com, safebrowsing.googleapis.com, update.googleapis.com, firebaseinstallations.googleapis.com, app-measurement.com</td>
    </tr>
    <tr>
      <td><strong>Microsoft</strong></td>
      <td>teams-aria, teams-watson, teams-updater, office-telemetry</td>
      <td>mobile.pipe.aria.microsoft.com, watson.microsoft.com, ecs.office.com, config.edge.skype.com</td>
    </tr>
    <tr>
      <td><strong>Other</strong></td>
      <td>adobe-daemons, zoom-daemon, mullvad, teamviewer, betterdisplay</td>
      <td>cc-api-data.adobe.io, log-gateway.zoom.us, am.i.mullvad.net, client.teamviewer.com, betterdisplay.pro</td>
    </tr>
  </tbody>
</table>

<details>
<summary><strong>Toggle Items</strong> &mdash; <code>defaults</code> / <code>launchctl</code> / <code>spctl</code> / <code>systemsetup</code></summary>

&nbsp;

| ID | Method | Level | What It Does |
|:---|:-------|:------|:-------------|
| `autosubmit` | defaults | privileged | Crash &amp; Diagnostic Reports |
| `seedauto` | defaults | privileged | Apple Seed Auto-Submit |
| `thirdparty` | defaults | privileged | Third-Party Data Sharing |
| `spotlight-suggest` | defaults | user | Spotlight Suggestions |
| `siri-improve` | defaults | user | Improve Siri &amp; Dictation |
| `siri-visible` | defaults | user | Siri Menu Bar Icon |
| `helium-uma` | defaults | user | Helium UMA Metrics |
| `ghostty-sparkle` | defaults | user | Ghostty Update Checks |
| `gatekeeper` | spctl | privileged | GateKeeper Notarization |
| `ssh` | systemsetup | privileged | SSH Remote Login |
| `smb` | launchctl | privileged | SMB File Sharing |
| `chatgpt-agent` | launchctl | user | ChatGPT LaunchAgent |
| `ocsp` | hosts | privileged | OCSP Certificate Check |
| `location` | defaults | privileged | Location Services |

</details>

<details>
<summary><strong>Info-Only</strong> &mdash; no external endpoint or shared iCloud domain</summary>

&nbsp;

These items appear in the dashboard for visibility but cannot be individually blocked:

- **aireporting** &mdash; Apple Intelligence Reporting (internal CoreAnalytics)
- **settings-analytics** &mdash; System Settings Analytics (internal CoreAnalytics)
- **mdns** &mdash; mDNS/Bonjour (LAN multicast, needs PF not DNS)
- **safari-bookmarks**, **icloud-photos**, **icloud-keychain** &mdash; share `api.apple-cloudkit.com` with all iCloud (use <code>icloud-all</code> to block everything)
- **icloud-desktop**, **airplay** &mdash; System Settings UI only
- **quicktime**, **preview**, **textedit**, **dictionary**, **finder**, **trash** &mdash; clean apps, no telemetry

</details>

## File Structure

```
Sources/
  Shared/              CommandProtocol, ToggleRegistry, DomainValidator, DaemonClient
  Daemon/              SocketServer, CommandRouter, Handlers/, Allowlists
  Server/              Routes, FrontendMiddleware, UserToggles
  MenuBar/             NSStatusItem menu bar app
Config/
  com.privacy.togglesd.plist    LaunchDaemon (root)
  com.privacy.server.plist      LaunchAgent (user)
Scripts/
  install.sh                    Build, install, bootstrap
  uninstall.sh                  Clean removal
```

## Uninstall

```bash
./Scripts/uninstall.sh
```

Removes both services, binaries, plists, the PF anchor, and all `# privacy-toggles:managed` lines from `/etc/hosts`.

---

<sub>Built with Swift&nbsp;6, <a href="https://github.com/hummingbird-project/hummingbird">Hummingbird</a>, and zero trust in telemetry.</sub>
