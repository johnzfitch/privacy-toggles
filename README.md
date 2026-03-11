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
  <a href="#how-it-works">Architecture</a>&ensp;&middot;&ensp;
  <a href="#toggle-registry">Registry</a>&ensp;&middot;&ensp;
  <a href="#security-model">Security</a>
</p>

---

Privacy Toggles is a two-process, privilege-separated system that gives you a single web dashboard to control every piece of telemetry, analytics, and phone-home behavior on your Mac&hairsp;&mdash;&hairsp;from Apple&rsquo;s own diagnostics daemons to third-party apps like ChatGPT, Teams, and Adobe&nbsp;CC.

<dl>
  <dt>26 blockable endpoints</dt>
  <dd>DNS sinkhole via <code>/etc/hosts</code> with atomic writes and tagged lines</dd>
  <dt>11 toggle switches</dt>
  <dd><code>defaults</code>, <code>launchctl</code>, <code>spctl</code>, and <code>systemsetup</code> commands</dd>
  <dt>13 categories</dt>
  <dd>Apple, iCloud, Google, Microsoft, OpenAI, Anthropic, Adobe, Zoom, and more</dd>
</dl>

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

## How It Works

```mermaid
flowchart TB
    Browser["Browser\n127.0.0.1:9470"]
    Server["privacy-server\nHummingbird HTTP\nLaunchAgent · user"]
    Daemon["privacy-togglesd\nPOSIX sockets · zero deps\nLaunchDaemon · root"]
    Hosts["/etc/hosts"]
    Defaults["defaults write"]
    Launchctl["launchctl"]

    Browser -- "HTTP API" --> Server
    Server -- "AF_UNIX\n/var/run/privacy-toggles.sock" --> Daemon
    Daemon -- "atomic write" --> Hosts
    Daemon -- "privileged" --> Defaults
    Daemon -- "privileged" --> Launchctl
```

<dl>
  <dt><code>privacy-server</code></dt>
  <dd>User-level HTTP server (<a href="https://github.com/hummingbird-project/hummingbird">Hummingbird&nbsp;2</a>). Serves the Aqua-style frontend, proxies commands to the daemon over a Unix socket. Runs as your user via <code>LaunchAgent</code>.</dd>

  <dt><code>privacy-togglesd</code></dt>
  <dd>Root daemon with <strong>zero external dependencies</strong> (269&hairsp;KB binary). Validates every command against compile-time allowlists before executing. Authenticates peers via <code>getpeereid()</code>. Runs as root via <code>LaunchDaemon</code>.</dd>
</dl>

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

## Security Model

> [!WARNING]
> This tool modifies system files (<code>/etc/hosts</code>) and runs a root daemon.
> Review the source before installing.

<dl>
  <dt>Privilege separation</dt>
  <dd>The HTTP server runs as your user and <em>cannot</em> modify system files directly. It must request changes from the root daemon over a Unix socket.</dd>

  <dt>Compile-time allowlists</dt>
  <dd>The daemon validates every <code>defaults</code> domain/key, <code>launchctl</code> label, and <code>/etc/hosts</code> domain against fixed sets compiled into the binary. It cannot be tricked into writing arbitrary values.</dd>

  <dt>Peer authentication</dt>
  <dd><code>getpeereid()</code> on every socket connection. Only <code>uid&nbsp;0</code> or <code>gid&nbsp;20</code> (staff) are accepted.</dd>

  <dt>Atomic writes</dt>
  <dd><code>/etc/hosts</code> modifications use write-to-temp + rename. Tagged with <code># privacy-toggles:managed</code> for clean removal.</dd>

  <dt>No network access</dt>
  <dd>The daemon makes zero outbound connections. It only listens on a local Unix socket.</dd>
</dl>

## File Structure

```
Sources/
  Shared/              CommandProtocol, ToggleRegistry, DomainValidator
  Daemon/              SocketServer, CommandRouter, Handlers/, Allowlists
  Server/              DaemonClient, Routes, FrontendMiddleware, UserToggles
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
