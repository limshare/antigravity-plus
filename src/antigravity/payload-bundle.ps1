function Get-AntigravityPayloadBundle {
    $shared = Get-AntigravityRtlSharedHelpers
    $rtl = Get-AntigravityRtlPayload
    $ui = Get-AntigravityUiEnhancementsPayload
    $badge = Get-AntigravityContextBadgePayload
    $sidebar = Get-AntigravitySidebarEnhancementsPayload
    $composerTopBar = Get-AntigravityComposerTopBarPayload
    $newWindow = Get-AntigravityNewWindowButtonPayload

    return @"
// Antigravity Plus Runtime Bundle
(function() {
    if (window.__ANTIGRAVITY_PLUS_HEALTH && window.__ANTIGRAVITY_PLUS_HEALTH.intervalId) {
        try { clearInterval(window.__ANTIGRAVITY_PLUS_HEALTH.intervalId); } catch (e) {}
    }

    const healthModules = {};
    let lastHealthWarnSig = '';
    let didSetHealthBadge = false;

    function reportHealth(name, status, reason, details) {
        healthModules[name] = {
            status: status || 'ok',
            reason: reason || null,
            details: details || null,
            updatedAt: Date.now()
        };
    }

    function checkModule(name, ok, degradedReason, details) {
        const existing = healthModules[name];
        if (existing && existing.status === 'error') return;
        reportHealth(name, ok ? 'ok' : 'degraded', ok ? null : degradedReason, details || null);
    }

    function evaluateAllHealth() {
        checkModule('shared', typeof window.__ANTIGRAVITY_PLUS_RTL_SHARED === 'object' || true, 'shared_missing');

        const rtlOk = Boolean(window.__ANTIGRAVITY_PLUS_RTL_INSTALLED);
        const rtlSelfOk = !window.__ANTIGRAVITY_PLUS_RTL_SELF_CHECK || window.__ANTIGRAVITY_PLUS_RTL_SELF_CHECK.ok !== false;
        checkModule('rtl', rtlOk && rtlSelfOk, !rtlOk ? 'rtl_not_installed' : 'rtl_self_check_failed', window.__ANTIGRAVITY_PLUS_RTL_SELF_CHECK || null);

        checkModule('ui', Boolean(window.__ANTIGRAVITY_PLUS_UI_INSTALLED), 'ui_not_installed');

        const hasBadgeAnchor = Boolean(document.querySelector('[data-testid="title-menu-bar"], [data-testid="model-selector-trigger"]'));
        const hasBadgeEl = Boolean(document.querySelector('[data-gemini-plus-top-badge]'));
        const badgeOk = Boolean(window.__ANTIGRAVITY_PLUS_CONTEXT_BADGE) && (!hasBadgeAnchor || hasBadgeEl);
        checkModule('badge', badgeOk, !window.__ANTIGRAVITY_PLUS_CONTEXT_BADGE ? 'badge_not_installed' : 'badge_not_rendered', { hasBadgeAnchor, hasBadgeEl });

        if (!window.__GEMINI_PLUS_SIDEBAR_ENHANCEMENTS) {
            checkModule('sidebar', false, 'sidebar_not_installed');
        } else if (!healthModules.sidebar) {
            checkModule('sidebar', true, null);
        }

        const hasConversationView = Boolean(document.querySelector('[data-testid="conversation-view"]'));
        const hasTopBarEl = Boolean(document.querySelector('[data-gemini-plus-composer-top-bar]'));
        const topBarOk = Boolean(window.__GEMINI_PLUS_COMPOSER_TOP_BAR) && (!hasConversationView || hasTopBarEl);
        checkModule('composerTopBar', topBarOk, !window.__GEMINI_PLUS_COMPOSER_TOP_BAR ? 'composer_top_bar_not_installed' : 'composer_top_bar_not_rendered', { hasConversationView, hasTopBarEl });

        const hasProjectCards = Boolean(document.querySelector('button[data-project-card]'));
        const hasNewWinBtn = Boolean(document.querySelector('[data-testid="title-menu-bar-new-window-btn"], [data-antigravity-plus-new-window-wrapper]'));
        const newWinOk = Boolean(window.__ANTIGRAVITY_PLUS_NEW_WINDOW_BUTTON) && (!hasProjectCards || hasNewWinBtn);
        checkModule('newWindowButton', newWinOk, !window.__ANTIGRAVITY_PLUS_NEW_WINDOW_BUTTON ? 'new_window_btn_not_installed' : 'new_window_btn_not_rendered', { hasProjectCards, hasNewWinBtn });

        return getHealthSummary();
    }

    function getHealthSummary() {
        const unhealthy = Object.entries(healthModules)
            .filter(([, m]) => m && (m.status === 'error' || m.status === 'degraded'))
            .map(([name, m]) => ({ name, status: m.status, reason: m.reason }));
        return {
            overallStatus: unhealthy.length > 0 ? 'degraded' : 'ok',
            unhealthy,
            modules: healthModules
        };
    }

    function notifyHealth() {
        const summary = getHealthSummary();
        if (summary.unhealthy.length > 0) {
            const sig = summary.unhealthy.map(u => u.name + ':' + u.status + ':' + (u.reason || '')).join('|');
            if (lastHealthWarnSig !== sig) {
                lastHealthWarnSig = sig;
                console.warn('[Antigravity Plus] Health degraded:', summary.unhealthy);
            }
            if (window.__ANTIGRAVITY_PLUS_CONTEXT_BADGE && typeof window.__ANTIGRAVITY_PLUS_CONTEXT_BADGE.setStatus === 'function') {
                didSetHealthBadge = true;
                const names = summary.unhealthy.map(u => u.name).join(', ');
                window.__ANTIGRAVITY_PLUS_CONTEXT_BADGE.setStatus('\u26A0 ' + names + ' broken (run -Doctor)');
            }
        } else {
            lastHealthWarnSig = '';
            if (didSetHealthBadge) {
                didSetHealthBadge = false;
                if (window.__ANTIGRAVITY_PLUS_CONTEXT_BADGE && typeof window.__ANTIGRAVITY_PLUS_CONTEXT_BADGE.clearStatus === 'function') {
                    window.__ANTIGRAVITY_PLUS_CONTEXT_BADGE.clearStatus();
                }
            }
        }
        return summary;
    }

    window.__ANTIGRAVITY_PLUS_HEALTH = {
        modules: healthModules,
        report: reportHealth,
        evaluate: function() { evaluateAllHealth(); return notifyHealth(); },
        getSummary: getHealthSummary,
        intervalId: null
    };

    try {
        $shared
    } catch(e) {
        console.error('[Antigravity Plus] Shared helpers error:', e);
        reportHealth('shared', 'error', e && e.message ? e.message : String(e));
    }
    try {
        $rtl
    } catch(e) {
        console.error('[Antigravity Plus] RTL payload error:', e);
        reportHealth('rtl', 'error', e && e.message ? e.message : String(e));
    }
    try {
        $ui
    } catch(e) {
        console.error('[Antigravity Plus] UI payload error:', e);
        reportHealth('ui', 'error', e && e.message ? e.message : String(e));
    }
    try {
        $badge
    } catch(e) {
        console.error('[Antigravity Plus] Badge payload error:', e);
        reportHealth('badge', 'error', e && e.message ? e.message : String(e));
    }
    try {
        $sidebar
    } catch(e) {
        console.error('[Antigravity Plus] Sidebar payload error:', e);
        reportHealth('sidebar', 'error', e && e.message ? e.message : String(e));
    }
    try {
        $composerTopBar
    } catch(e) {
        console.error('[Antigravity Plus] Composer top bar payload error:', e);
        reportHealth('composerTopBar', 'error', e && e.message ? e.message : String(e));
    }
    try {
        $newWindow
    } catch(e) {
        console.error('[Antigravity Plus] New window button payload error:', e);
        reportHealth('newWindowButton', 'error', e && e.message ? e.message : String(e));
    }
    try {
        window.__GEMINI_PLUS_INJECTION_READY = true;
        setTimeout(function() {
            try { window.__ANTIGRAVITY_PLUS_HEALTH.evaluate(); } catch (e) {}
        }, 1500);
        window.__ANTIGRAVITY_PLUS_HEALTH.intervalId = setInterval(function() {
            try { window.__ANTIGRAVITY_PLUS_HEALTH.evaluate(); } catch (e) {}
        }, 5000);
    } catch(e) {}
})();
"@
}
