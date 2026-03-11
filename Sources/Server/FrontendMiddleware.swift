import Foundation

/// Inject a JavaScript API adapter into the HTML before </body>.
/// This replaces the frontend's local-only toggle logic with fetch() calls
/// to the server API, and populates live state on page load.
func injectAPIAdapter(into html: String) -> String {
    let script = """
    <script>
    // === Privacy Toggles API Adapter ===
    // Injected by privacy-server — replaces local toggle stubs with live API calls.
    (function() {
        const API = '';  // Same origin

        // Override the toggle handler
        const origOnToggle = window.onToggle;
        window.onToggle = async function(id, checked) {
            const el = document.getElementById('toggle-' + id);
            try {
                const resp = await fetch(API + '/api/toggle/' + id, {
                    method: 'POST',
                    headers: {'Content-Type': 'application/json'},
                    body: JSON.stringify({enabled: checked})
                });
                const data = await resp.json();
                if (!resp.ok || data.error) {
                    console.error('Toggle failed:', id, data.error);
                    // Revert the checkbox
                    if (el) el.checked = !checked;
                    showToast(data.error || 'Toggle failed', 'error');
                } else {
                    showToast(id + ': ' + (checked ? 'ON' : 'OFF'), 'ok');
                }
            } catch(e) {
                console.error('Toggle error:', e);
                if (el) el.checked = !checked;
                showToast('Server unavailable', 'error');
            }
        };

        // Block/unblock handler for noToggle items
        window.onBlock = async function(id, block) {
            try {
                const method = block ? 'POST' : 'DELETE';
                const resp = await fetch(API + '/api/block/' + id, {method});
                const data = await resp.json();
                if (resp.ok) {
                    showToast(id + ': ' + (block ? 'BLOCKED' : 'UNBLOCKED'), 'ok');
                    refreshState();
                } else {
                    showToast(data.error || 'Block failed', 'error');
                }
            } catch(e) {
                showToast('Server unavailable', 'error');
            }
        };

        // Load live state on page load
        async function refreshState() {
            try {
                const resp = await fetch(API + '/api/state');
                const state = await resp.json();
                window._toggleState = state;  // Store for other uses

                for (const [id, value] of Object.entries(state)) {
                    // Update toggle checkboxes (sw-ID format in HTML)
                    const el = document.getElementById('sw-' + id);
                    if (el && el.type === 'checkbox') {
                        el.checked = (value === 'true' || value === '1');
                    }

                    // Find the row for this toggle by looking up in DATA
                    let row = null;
                    if (window.DATA) {
                        for (const sec of Object.values(DATA)) {
                            const item = sec.items?.find(i => i.id === id);
                            if (item) {
                                // Find row by name
                                document.querySelectorAll('.toggle-name').forEach(nameEl => {
                                    if (nameEl.textContent === item.name) {
                                        row = nameEl.closest('.toggle-row');
                                    }
                                });
                                break;
                            }
                        }
                    }

                    if (row) {
                        if (value === 'blocked') {
                            row.classList.add('is-blocked');
                            row.style.opacity = '0.6';
                            row.style.borderLeft = '3px solid #c44';
                        } else if (value === 'unblocked') {
                            row.classList.remove('is-blocked');
                            row.style.opacity = '';
                            row.style.borderLeft = '';
                        }

                        // Update block button text
                        const btn = row.querySelector('.block-btn');
                        if (btn) {
                            btn.textContent = value === 'blocked' ? 'Unblock' : 'Block';
                        }
                    }
                }
                updateDaemonStatus(true);
            } catch(e) {
                console.error('State fetch failed:', e);
                updateDaemonStatus(false);
            }
        }

        function updateDaemonStatus(ok) {
            let indicator = document.getElementById('daemon-status');
            if (!indicator) {
                indicator = document.createElement('div');
                indicator.id = 'daemon-status';
                indicator.style.cssText = 'position:fixed;bottom:10px;right:10px;padding:6px 12px;border-radius:6px;font-size:12px;font-family:monospace;z-index:9999;';
                document.body.appendChild(indicator);
            }
            indicator.textContent = ok ? 'daemon: connected' : 'daemon: offline';
            indicator.style.background = ok ? '#2d5a2d' : '#5a2d2d';
            indicator.style.color = '#fff';
        }

        function showToast(msg, type) {
            const toast = document.createElement('div');
            toast.textContent = msg;
            toast.style.cssText = 'position:fixed;top:20px;right:20px;padding:10px 16px;border-radius:8px;font-size:13px;font-family:monospace;z-index:10000;transition:opacity 0.3s;';
            toast.style.background = type === 'ok' ? '#1a3a1a' : '#4a1a1a';
            toast.style.color = '#fff';
            toast.style.border = '1px solid ' + (type === 'ok' ? '#3a6a3a' : '#6a3a3a');
            document.body.appendChild(toast);
            setTimeout(() => { toast.style.opacity = '0'; }, 2000);
            setTimeout(() => { toast.remove(); }, 2500);
        }

        // Add block buttons to noToggle items
        // Blockable item IDs from the daemon registry (items with blockDomains defined)
        const BLOCKABLE = new Set([
            // Apple Diagnostics
            'analyticsd', 'rtcreporting',
            // Apple Cloud
            'cloudtelemetry', 'pcc', 'modelcatalog', 'biome', 'fedstats',
            // Spotlight/Siri
            'suggestd',
            // Security
            'xprotect',
            // iCloud
            'icloud-all',
            // System
            'appstore-metrics',
            // Third-party
            'adobe-daemons', 'zoom-daemon', 'mullvad', 'teamviewer', 'betterdisplay',
            // Microsoft
            'teams-updater', 'teams-aria', 'teams-watson', 'office-telemetry',
            // Google/Helium
            'helium-uma', 'helium-safebrowsing', 'helium-variations', 'antigravity-shipit', 'firebase',
            // ChatGPT
            'chatgpt-api', 'chatgpt-sentry', 'chatgpt-segment', 'chatgpt-datadog',
            // Claude
            'claude-api', 'claude-sentry', 'claude-crx', 'claude-updates'
        ]);

        function addBlockButtons() {
            // Remove old buttons first
            document.querySelectorAll('.block-btn').forEach(b => b.remove());

            document.querySelectorAll('.info-tag').forEach(tag => {
                const row = tag.closest('.toggle-row');
                if (!row) return;
                // Extract ID from the cmd-toggle onclick or from nearby elements
                const cmdToggle = row.querySelector('.cmd-toggle');
                let id = null;
                if (cmdToggle) {
                    const match = cmdToggle.getAttribute('onclick')?.match(/toggleCmd\\(['"]([^'"]+)['"]/);
                    if (match) id = match[1];
                }
                // For info-only items, try to find ID from switch input
                if (!id) {
                    const sw = row.querySelector('input[id^="sw-"]');
                    if (sw) id = sw.id.replace('sw-', '');
                }
                // Last resort: look for item name in DATA
                if (!id) {
                    const name = row.querySelector('.toggle-name')?.textContent;
                    if (name && window.DATA) {
                        for (const sec of Object.values(DATA)) {
                            const item = sec.items?.find(i => i.name === name);
                            if (item) { id = item.id; break; }
                        }
                    }
                }
                if (!id || !BLOCKABLE.has(id)) return;

                const btn = document.createElement('button');
                btn.className = 'block-btn';
                btn.style.cssText = 'margin-left:8px;padding:2px 8px;border-radius:4px;border:1px solid #666;background:#333;color:#ccc;cursor:pointer;font-size:11px;';
                btn.dataset.toggleId = id;

                // Check current blocked state
                const isBlocked = row.classList.contains('is-blocked');
                btn.textContent = isBlocked ? 'Unblock' : 'Block';

                btn.onclick = function() {
                    const blocked = row.classList.contains('is-blocked');
                    window.onBlock(id, !blocked);
                };
                tag.parentNode.insertBefore(btn, tag.nextSibling);
            });
        }

        // Hook into renderMain to refresh state after category changes
        const origRenderMain = window.renderMain;
        if (typeof origRenderMain === 'function') {
            window.renderMain = function() {
                origRenderMain.apply(this, arguments);
                refreshState();
                addBlockButtons();
            };
        }

        // Initialize
        document.addEventListener('DOMContentLoaded', function() {
            refreshState();
            addBlockButtons();
            // Re-wrap renderMain if it wasn't defined yet
            if (!origRenderMain && typeof window.renderMain === 'function') {
                const rm = window.renderMain;
                window.renderMain = function() {
                    rm.apply(this, arguments);
                    refreshState();
                    addBlockButtons();
                };
            }
        });

        // Also try immediately in case DOM is already ready
        if (document.readyState !== 'loading') {
            refreshState();
            addBlockButtons();
        }
    })();
    </script>
    """

    // Inject before </body>
    if let range = html.range(of: "</body>", options: .caseInsensitive) {
        var modified = html
        modified.insert(contentsOf: "\n" + script + "\n", at: range.lowerBound)
        return modified
    }
    // Fallback: append
    return html + "\n" + script
}
